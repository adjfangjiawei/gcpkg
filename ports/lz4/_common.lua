-- Shared atomic factory for `ports/lz4/*`
-- ZERO vendored `xxhash.c`/`xxhash.h`: `lz4/frame` patches `#include "xxhash.h"` -> `#include <xxhash.h>`
-- and links `ports/xxhash--cyan4973/xxh32` directly; `lz4/block` & `lz4/hc` have ZERO xxHash dependency!
local util = require("gcpkg.util")
local M = {}

function M.resolve_inputs(ctx)
    if ctx.mode and ctx.mode ~= "source" then return nil end
    local recipe = ctx.use("plugins/recipe")
    return recipe.resolve_inputs(ctx)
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
        description = opts.pc_description or opts.pc_name,
        version = verInfo.version,
        requires = opts.pc_requires,
        requires_private = opts.pc_requires_private,
        libs = { "-l" .. opts.lib_name },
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
    local fs = ctx.fs
    local src = recipe.acquire_source(ctx)
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(incDir)
    for _, h in ipairs({ "lz4.h", "lz4hc.h", "lz4frame.h", "lz4frame_static.h", "lz4file.h" }) do
        local p = util.join(src, "lib", h)
        if fs.isfile(p) then fs.copy(p, util.join(incDir, h)) end
    end
    local lic = util.join(src, "LICENSE")
    if fs.isfile(lic) then
        fs.mkdirs(util.join(ctx.prefix, "share", "licenses", "lz4"))
        fs.copy(lic, util.join(ctx.prefix, "share", "licenses", "lz4", "LICENSE"))
    end
    local atomic = recipe.atomic
    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = "lz4Headers",
        target = "LZ4::headers",
        version = ctx.version,
        kind = "INTERFACE",
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = "liblz4-headers",
        description = "Canonical public headers for LZ4",
        version = ctx.version,
        libs = {},
    })
    return {
        includes = { incDir },
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", "lz4Headers") },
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
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local src = recipe.acquire_source(ctx)
        local hdrDep = assert(ctx.dep("ports/lz4/headers"), "missing ports/lz4/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local incDirs = { hdrInc }
        local linkLibs, depKeys = {}, {}
        local findDeps = {
            { package = "lz4Headers", key = hdrDep.key, target = "LZ4::headers" },
        }
        local linkTargets = { "LZ4::headers" }
        local pcRequires = { "liblz4-headers" }

        for _, ds in ipairs(cfg.deps or {}) do
            local d = assert(ctx.dep(ds.id), "missing dependency " .. ds.id)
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

        local sources = {}
        local patchWork = util.join(ctx.build_dir, "patched_src")
        for _, rel in ipairs(cfg.sources) do
            local sp = util.join(src, rel)
            assert(ctx.fs.isfile(sp), "lz4/" .. cfg.name .. ": missing source " .. sp)
            if cfg.patches and cfg.patches[rel] then
                local dst = util.join(patchWork, rel)
                atomic.patch_file_anchors(sp, dst, cfg.patches[rel], { port = ctx.name })
                sources[#sources + 1] = dst
            else
                sources[#sources + 1] = sp
            end
        end

        local defines = {}
        for _, d in ipairs(cfg.defines or {}) do defines[#defines + 1] = d end
        if isShared and prof.os == "windows" then defines[#defines + 1] = "LZ4_DLL_EXPORT=1" end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.build_atomic_lib(ctx, {
            lib_name = cfg.lib_name,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 1),
            shared = isShared,
            languages = "C",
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
            cmake_target = "LZ4::" .. cfg.cmake_target,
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
