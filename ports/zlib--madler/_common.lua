-- Shared atomic factory for `ports/zlib--madler/*` (multi-version 1.2.13 / 1.3.1+, ZERO upstream giant CMakeLists.txt)
local util = require("gcpkg.util")
local M = {}

function M.resolve_inputs(ctx)
    if ctx.mode and ctx.mode ~= "source" then return nil end
    local recipe = ctx.use("plugins/recipe")
    return recipe.resolve_inputs(ctx)
end

function M.posix_defines(prof)
    if prof.os == "windows" then return {} end
    if prof.os == "linux" then
        return { "HAVE_UNISTD_H", "HAVE_STDARG_H", "Z_HAVE_UNISTD_H", "_LARGEFILE64_SOURCE=1" }
    end
    return { "HAVE_UNISTD_H", "HAVE_STDARG_H", "Z_HAVE_UNISTD_H" }
end

function M.export_lib_metadata(ctx, atomic, prof, opts)
    local isShared = opts.shared == true
    local verInfo = atomic.parse_semver(opts.version or ctx.version) or { version = ctx.version, major = 1 }
    local sover = tostring(opts.soversion or "1")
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
    local atomic = recipe.atomic
    local fs = ctx.fs
    local src = recipe.acquire_source(ctx)
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(incDir)
    for _, h in ipairs({ "zlib.h", "zconf.h" }) do
        local p = util.join(src, h)
        assert(fs.isfile(p), "zlib/headers: missing " .. h)
        fs.copy(p, util.join(incDir, h))
    end
    local docDir = util.join(ctx.prefix, "share", "doc", "zlib")
    fs.mkdirs(docDir)
    for _, f in ipairs({ "LICENSE", "README" }) do
        local s = util.join(src, f)
        if fs.isfile(s) then fs.copy(s, util.join(docDir, f)) end
    end
    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = "ZLIBHeaders",
        target = "ZLIB::headers",
        version = ctx.version,
        kind = "INTERFACE",
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = "zlib-headers",
        description = "Canonical public headers for zlib",
        version = ctx.version,
        libs = {},
    })
    return {
        includes = { incDir },
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", "ZLIBHeaders") },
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
        local hdrDep = assert(ctx.dep("ports/zlib--madler/headers"), "missing ports/zlib--madler/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local sources = {}
        for _, rel in ipairs(cfg.sources) do
            local sp = util.join(src, rel)
            assert(ctx.fs.isfile(sp), "zlib/" .. cfg.name .. ": missing source " .. sp)
            sources[#sources + 1] = sp
        end

        local linkLibs, depKeys = {}, {}
        local findDeps = {
            { package = "ZLIBHeaders", key = hdrDep.key, target = "ZLIB::headers" },
        }
        local linkTargets = { "ZLIB::headers" }
        local pcRequires = { "zlib-headers" }
        for _, ds in ipairs(cfg.deps or {}) do
            local d = assert(ctx.dep(ds.id), "missing dependency " .. ds.id)
            local lp = assert(atomic.find_dep_lib(d, { ds.lib }), "missing library for " .. ds.id)
            linkLibs[#linkLibs + 1] = lp
            depKeys[#depKeys + 1] = d.key
            findDeps[#findDeps + 1] = { package = ds.cmake_package, key = d.key, target = ds.cmake_target }
            linkTargets[#linkTargets + 1] = ds.cmake_target
            pcRequires[#pcRequires + 1] = ds.pc_name
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.build_atomic_lib(ctx, {
            lib_name = cfg.lib_name,
            version = verInfo.version,
            soversion = "1",
            shared = isShared,
            languages = "C",
            sources = sources,
            include_dirs = { src, hdrInc },
            defines = M.posix_defines(prof),
            link_libs = linkLibs,
            dep_keys = depKeys,
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return M.export_lib_metadata(ctx, atomic, prof, {
            lib_name = cfg.lib_name,
            cmake_package = cfg.cmake_package,
            cmake_target = "ZLIB::" .. cfg.cmake_target,
            pc_name = cfg.pc_name,
            pc_description = cfg.pc_description,
            pc_requires = pcRequires,
            version = verInfo.version,
            soversion = "1",
            shared = isShared,
            hdr_inc = hdrInc,
            find_deps = findDeps,
            link_libraries = linkTargets,
        })
    end
end

return M
