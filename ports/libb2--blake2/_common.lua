-- Shared atomic factory for `ports/libb2--blake2/*` (SOLE owner of BLAKE2s/b/sp/bp across gcpkg, ZERO upstream ./configure)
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
    local fs = ctx.fs
    local src = recipe.acquire_source(ctx)
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(incDir)
    local blake2h = util.join(src, "src", "blake2.h")
    assert(fs.isfile(blake2h), "libb2/headers: missing src/blake2.h")
    fs.copy(blake2h, util.join(incDir, "blake2.h"))
    local lic = util.join(src, "COPYING")
    if fs.isfile(lic) then
        fs.mkdirs(util.join(ctx.prefix, "share", "licenses", "libb2"))
        fs.copy(lic, util.join(ctx.prefix, "share", "licenses", "libb2", "COPYING"))
    end
    local atomic = recipe.atomic
    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = "libb2Headers",
        target = "libb2::headers",
        version = ctx.version,
        kind = "INTERFACE",
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = "libb2-headers",
        description = "Canonical public header for libb2 (blake2.h)",
        version = ctx.version,
        libs = {},
    })
    return {
        includes = { incDir },
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", "libb2Headers") },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
        exports_link_artifacts = false,
    }
end

function M.build_algorithm_atom(cfg)
    return function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local src = recipe.acquire_source(ctx)
        local hdrDep = assert(ctx.dep("ports/libb2--blake2/headers"), "missing ports/libb2--blake2/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local sources = {}
        for _, rel in ipairs(cfg.sources) do
            local p = util.join(src, rel)
            assert(ctx.fs.isfile(p), "libb2/" .. cfg.name .. ": missing source " .. p)
            sources[#sources + 1] = p
        end

        local linkLibs, depKeys = {}, {}
        local findDeps = {
            { package = "libb2Headers", key = hdrDep.key, target = "libb2::headers" },
        }
        local linkTargets = { "libb2::headers" }
        local pcRequires = { "libb2-headers" }
        for _, depSpec in ipairs(cfg.atom_deps or {}) do
            local d = assert(ctx.dep(depSpec.id), "missing dependency " .. depSpec.id)
            local lp = assert(atomic.find_dep_lib(d, { depSpec.lib }), "missing library for " .. depSpec.id)
            linkLibs[#linkLibs + 1] = lp
            depKeys[#depKeys + 1] = d.key
            findDeps[#findDeps + 1] = { package = depSpec.cmake_package, key = d.key, target = depSpec.cmake_target }
            linkTargets[#linkTargets + 1] = depSpec.cmake_target
            pcRequires[#pcRequires + 1] = depSpec.pc_name
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.build_atomic_lib(ctx, {
            lib_name = cfg.lib_name,
            version = verInfo.version,
            soversion = "1",
            shared = isShared,
            languages = "C",
            sources = sources,
            include_dirs = { util.join(src, "src"), hdrInc },
            link_libs = linkLibs,
            dep_keys = depKeys,
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return M.export_lib_metadata(ctx, atomic, prof, {
            lib_name = cfg.lib_name,
            cmake_package = cfg.cmake_package,
            cmake_target = "libb2::" .. cfg.cmake_target,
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
