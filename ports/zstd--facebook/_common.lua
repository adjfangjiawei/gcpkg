-- Shared atomic factory for `ports/zstd--facebook/*`
-- ZERO upstream `build/cmake/CMakeLists.txt`, ZERO vendored `lib/common/xxhash.{c,h}`:
-- patches `zstd_internal.h` in an isolated work copy to `#include <xxhash.h>` and links ONLY `ports/xxhash--cyan4973/xxh64`!
local util = require("gcpkg.util")
local M = {}

function M.resolve_inputs(ctx)
    if ctx.mode and ctx.mode ~= "source" then return nil end
    local recipe = ctx.use("plugins/recipe")
    return recipe.resolve_inputs(ctx)
end

-- Prepare an isolated work copy of `lib/common/zstd_internal.h` patched to use external `<xxhash.h>`
-- and remove any extracted vendored `xxhash.{c,h}` from the work include path.
function M.prepare_patched_common_inc(ctx, atomic, srcDir)
    local patchCommon = util.join(ctx.build_dir, "patched_common")
    ctx.fs.mkdirs(patchCommon)
    local origH = util.join(srcDir, "lib", "common", "zstd_internal.h")
    if ctx.fs.isfile(origH) then
        atomic.patch_file_anchors(origH, util.join(patchCommon, "zstd_internal.h"), {
            {
                desc = "replace vendored local xxhash.h include with owning port <xxhash.h>",
                find = '#include "xxhash.h"',
                replace = "#include <xxhash.h>",
            },
        }, { port = ctx.name })
    end
    return patchCommon
end

function M.export_lib_metadata(ctx, atomic, prof, opts)
    local isShared = opts.shared == true
    local verInfo = atomic.parse_semver(opts.version or ctx.version) or { version = ctx.version, major = 1 }
    local sover = tostring(opts.soversion or verInfo.major or 1)
    local names = atomic.shared_lib_names(opts.lib_name, verInfo.version, sover, prof.os)
    ctx.fs.mkdirs(util.join(ctx.prefix, "include"))
    local loc = isShared and ((prof.os == "windows") and ("bin/" .. names.real) or ("lib/" .. names.real))
        or ("lib/" .. names.static)
    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = opts.cmake_package,
        target = opts.cmake_target,
        alias = opts.cmake_alias,
        version = verInfo.version,
        kind = isShared and "SHARED" or "STATIC",
        location = loc,
        soname = isShared and names.soname or nil,
        find_deps = opts.find_deps,
        link_libraries = opts.link_libraries,
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = opts.pc_name,
        file = opts.pc_file or opts.pc_name,
        description = opts.pc_description or opts.pc_name,
        version = verInfo.version,
        requires = opts.pc_requires,
        requires_private = opts.pc_requires_private,
        libs = { "-l" .. opts.lib_name },
        libs_private = opts.pc_libs_private,
    })
    local incs = {}
    if opts.hdr_inc then incs[#incs + 1] = opts.hdr_inc end
    return {
        includes = incs,
        libdirs = { util.join(ctx.prefix, "lib") },
        libs = { opts.lib_name },
        linkage = isShared and "shared" or "static",
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", opts.cmake_package) },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
    }
end

function M.build_headers(ctx)
    local recipe = ctx.use("plugins/recipe")
    local atomic = recipe.atomic
    local fs = ctx.fs
    local src = recipe.acquire_source(ctx)
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(incDir)
    for _, h in ipairs({ "zstd.h", "zstd_errors.h", "zdict.h" }) do
        local sp = util.join(src, "lib", h)
        assert(fs.isfile(sp), "zstd/headers: missing lib/" .. h)
        fs.copy(sp, util.join(incDir, h))
    end
    local licDir = util.join(ctx.prefix, "share", "licenses", "zstd")
    fs.mkdirs(licDir)
    for _, f in ipairs({ "LICENSE", "COPYING" }) do
        local sp = util.join(src, f)
        if fs.isfile(sp) then fs.copy(sp, util.join(licDir, f)) end
    end
    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = "zstdHeaders",
        target = "zstd::headers",
        version = ctx.version,
        kind = "INTERFACE",
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = "libzstd-headers",
        description = "Canonical public headers for Zstandard",
        version = ctx.version,
        libs = {},
    })
    return {
        includes = { incDir },
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", "zstdHeaders") },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
        exports_link_artifacts = false,
    }
end

function M.build_atom(cfg)
    return function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local af = ctx.active_features or {}
        local isShared = af.shared == true

        local src = recipe.acquire_source(ctx)
        local hdrDep = assert(ctx.dep("ports/zstd--facebook/headers"), "missing ports/zstd--facebook/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")
        local xxhHdr = ctx.dep("ports/xxhash--cyan4973/headers")
        local xxhDep = ctx.dep("ports/xxhash--cyan4973/xxh64")

        local patchCommon = M.prepare_patched_common_inc(ctx, atomic, src)
        -- Put patched common dir + external xxHash headers BEFORE `src/lib/common`
        -- so vendored `lib/common/xxhash.h` can NEVER shadow `ports/xxhash--cyan4973/headers`!
        local incDirs = { patchCommon }
        if xxhHdr then
            for _, d in ipairs(xxhHdr.includes or {}) do incDirs[#incDirs + 1] = d end
        end
        if xxhDep then
            for _, d in ipairs(xxhDep.includes or {}) do incDirs[#incDirs + 1] = d end
        end
        incDirs[#incDirs + 1] = hdrInc
        incDirs[#incDirs + 1] = util.join(src, "lib")
        incDirs[#incDirs + 1] = util.join(src, "lib", "common")
        for _, sub in ipairs(cfg.extra_inc_subdirs or {}) do
            incDirs[#incDirs + 1] = util.join(src, sub)
        end

        local sources = {}
        local langs = "C"
        for _, rel in ipairs(cfg.sources or {}) do
            local sp = util.join(src, rel)
            assert(ctx.fs.isfile(sp), "zstd/" .. cfg.name .. ": missing source " .. sp)
            sources[#sources + 1] = sp
        end
        if cfg.asm_x86_64 and prof.arch == "x86_64" and prof.os ~= "windows" then
            for _, rel in ipairs(cfg.asm_x86_64) do
                local sp = util.join(src, rel)
                if ctx.fs.isfile(sp) then
                    sources[#sources + 1] = sp
                    langs = "C ASM"
                end
            end
        end

        local defines = {}
        for _, d in ipairs(cfg.defines or {}) do defines[#defines + 1] = d end
        if af.multithread then defines[#defines + 1] = "ZSTD_MULTITHREAD" end
        if cfg.legacy_define then
            defines[#defines + 1] = (af.legacy ~= false and ctx.dep("ports/zstd--facebook/legacy"))
                and "ZSTD_LEGACY_SUPPORT=5" or "ZSTD_LEGACY_SUPPORT=0"
        end
        if cfg.asm_x86_64 and (prof.arch ~= "x86_64" or prof.os == "windows") then
            defines[#defines + 1] = "ZSTD_DISABLE_ASM=1"
        end
        if isShared and prof.os == "windows" then defines[#defines + 1] = "ZSTD_DLL_EXPORT=1" end

        local linkLibs, depKeys = {}, {}
        local findDeps = {
            { package = "zstdHeaders", key = hdrDep.key, target = "zstd::headers" },
        }
        local linkTargets = { "zstd::headers" }
        local pcRequires = { "libzstd-headers" }
        for _, ds in ipairs(cfg.deps or {}) do
            local d = ctx.dep(ds.id)
            if d or not ds.optional then
                assert(d, "missing dependency " .. ds.id)
                for _, inc in ipairs(d.includes or {}) do incDirs[#incDirs + 1] = inc end
                if ds.lib then
                    local lp = assert(atomic.find_dep_lib(d, { ds.lib }), "missing library for " .. ds.id)
                    linkLibs[#linkLibs + 1] = lp
                    depKeys[#depKeys + 1] = d.key
                end
                if ds.cmake_package and ds.cmake_target then
                    findDeps[#findDeps + 1] = { package = ds.cmake_package, key = d.key, target = ds.cmake_target }
                    linkTargets[#linkTargets + 1] = ds.cmake_target
                end
                if ds.pc_name then pcRequires[#pcRequires + 1] = ds.pc_name end
            end
        end
        if af.multithread and prof.os ~= "windows" and prof.os ~= "macos" and prof.os ~= "darwin" then
            linkLibs[#linkLibs + 1] = "pthread"
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.build_atomic_lib(ctx, {
            lib_name = cfg.lib_name,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 1),
            shared = isShared,
            languages = langs,
            sources = sources,
            include_dirs = incDirs,
            defines = defines,
            link_libs = linkLibs,
            dep_keys = depKeys,
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return M.export_lib_metadata(ctx, atomic, prof, {
            lib_name = cfg.lib_name,
            cmake_package = cfg.cmake_package,
            cmake_target = "zstd::" .. cfg.cmake_target,
            pc_name = cfg.pc_name,
            pc_description = cfg.pc_description,
            pc_requires = pcRequires,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 1),
            shared = isShared,
            hdr_inc = hdrInc,
            find_deps = findDeps,
            link_libraries = linkTargets,
        })
    end
end

return M
