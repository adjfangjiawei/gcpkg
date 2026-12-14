-- Shared atomic factory for `ports/xz--tukaani-project/*`
-- ZERO upstream CMakeLists.txt / ./configure! L0 `config` holds ONLY pure platform facts (§7.0.2);
-- algorithm/filter feature macros are scoped strictly to the individual functional atoms & `stream`.
local util = require("gcpkg.util")
local M = {}

function M.resolve_inputs(ctx)
    if ctx.mode and ctx.mode ~= "source" then return nil end
    local recipe = ctx.use("plugins/recipe")
    return recipe.resolve_inputs(ctx)
end

function M.export_lib_metadata(ctx, atomic, prof, opts)
    local isShared = opts.shared == true
    local verInfo = atomic.parse_semver(opts.version or ctx.version) or { version = ctx.version, major = 5 }
    local sover = tostring(opts.soversion or verInfo.major or 5)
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
        compile_definitions = (not isShared and opts.static_define) and { opts.static_define } or {},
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
        libs_private = opts.pc_libs_private,
        cflags = (not isShared and opts.static_define) and { "-D" .. opts.static_define } or {},
    })
    local incs = {}
    if opts.hdr_inc then incs[#incs + 1] = opts.hdr_inc end
    return {
        includes = incs,
        libdirs = { util.join(ctx.prefix, "lib") },
        libs = { opts.lib_name },
        defines = (not isShared and opts.static_define) and { opts.static_define } or {},
        linkage = isShared and "shared" or "static",
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", opts.cmake_package) },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
    }
end

function M.build_config(ctx)
    local recipe = ctx.use("plugins/recipe")
    local tc = ctx.use("plugins/toolchain/c-toolchain")
    local atomic = recipe.atomic
    local prof = tc.target_profile(ctx.target_facts)
    local fs = ctx.fs
    local src = recipe.acquire_source(ctx)

    local incDir = util.join(ctx.prefix, "include")
    local lzmaInc = util.join(incDir, "lzma")
    local privInc = util.join(ctx.prefix, "include", "gcpkg_xz_config")
    fs.mkdirs(lzmaInc)
    fs.mkdirs(privInc)

    local apiDir = util.join(src, "src", "liblzma", "api")
    assert(fs.isfile(util.join(apiDir, "lzma.h")), "xz/config: missing src/liblzma/api/lzma.h")
    fs.copy(util.join(apiDir, "lzma.h"), util.join(incDir, "lzma.h"))
    local subApi = util.join(apiDir, "lzma")
    for _, fn in ipairs(fs.listdir(subApi) or {}) do
        if fn:match("%.h$") then
            fs.copy(util.join(subApi, fn), util.join(lzmaInc, fn))
        end
    end

    local macroPath = util.join(ctx.port_dir, "..", "platform_macros.yaml")
    local tableDef = gcpkg.yaml.parse(assert(fs.read(macroPath), "xz/config: missing " .. macroPath))
    local macros = atomic.resolve_platform_macros(tableDef, prof, {
        PACKAGE_VERSION = '"' .. tostring(ctx.version) .. '"',
        VERSION = '"' .. tostring(ctx.version) .. '"',
    })
    atomic.render_config_h({
        output = util.join(privInc, "config.h"),
        guard = "GCPKG_XZ_CONFIG_H",
        macros = macros,
    })

    local lic = util.join(src, "COPYING")
    if fs.isfile(lic) then
        fs.mkdirs(util.join(ctx.prefix, "share", "licenses", "xz"))
        fs.copy(lic, util.join(ctx.prefix, "share", "licenses", "xz", "COPYING"))
    end

    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = "LibLZMAConfig",
        target = "LibLZMA::config",
        version = ctx.version,
        kind = "INTERFACE",
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = "liblzma-config",
        description = "L0 pure-platform config.h and public headers for liblzma",
        version = ctx.version,
        libs = {},
    })
    return {
        includes = { incDir },
        private_includes = { privInc },
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", "LibLZMAConfig") },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
        exports_link_artifacts = false,
    }
end

function M.xz_include_dirs(src, cfgDep)
    local cfgInc = (cfgDep.includes and cfgDep.includes[1]) or util.join(cfgDep.prefix, "include")
    local privInc = util.join(cfgDep.prefix, "include", "gcpkg_xz_config")
    return {
        privInc,
        cfgInc,
        util.join(src, "src", "common"),
        util.join(src, "src", "liblzma", "api"),
        util.join(src, "src", "liblzma", "common"),
        util.join(src, "src", "liblzma", "check"),
        util.join(src, "src", "liblzma", "lz"),
        util.join(src, "src", "liblzma", "rangecoder"),
        util.join(src, "src", "liblzma", "lzma"),
        util.join(src, "src", "liblzma", "delta"),
        util.join(src, "src", "liblzma", "simple"),
    }, cfgInc
end

function M.build_atom(cfg)
    return function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local src = recipe.acquire_source(ctx)
        local cfgDep = assert(ctx.dep("ports/xz--tukaani-project/config"), "missing ports/xz--tukaani-project/config")
        local incDirs, cfgInc = M.xz_include_dirs(src, cfgDep)

        local sources = {}
        if type(cfg.collect_sources) == "function" then
            sources = cfg.collect_sources(ctx, atomic, src, prof)
        else
            for _, rel in ipairs(cfg.sources or {}) do
                local sp = util.join(src, rel)
                assert(ctx.fs.isfile(sp), "xz/" .. cfg.name .. ": missing source " .. sp)
                sources[#sources + 1] = sp
            end
        end

        local defines = { "HAVE_CONFIG_H" }
        if not isShared then defines[#defines + 1] = "LZMA_API_STATIC" end
        local extraDefs = (type(cfg.defines) == "function") and cfg.defines(ctx, prof) or (cfg.defines or {})
        for _, d in ipairs(extraDefs) do defines[#defines + 1] = d end

        local linkLibs, depKeys = {}, {}
        local findDeps = {
            { package = "LibLZMAConfig", key = cfgDep.key, target = "LibLZMA::config" },
        }
        local linkTargets = { "LibLZMA::config" }
        local pcRequires = { "liblzma-config" }
        for _, ds in ipairs(cfg.deps or {}) do
            local d = ctx.dep(ds.id)
            if d or not ds.optional then
                assert(d, "missing dependency " .. ds.id)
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
        if prof.os ~= "windows" and prof.os ~= "macos" and prof.os ~= "darwin" and cfg.needs_pthread then
            linkLibs[#linkLibs + 1] = "pthread"
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 5 }
        atomic.build_atomic_lib(ctx, {
            lib_name = cfg.lib_name,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 5),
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
            cmake_target = "LibLZMA::" .. cfg.cmake_target,
            pc_name = cfg.pc_name,
            pc_description = cfg.pc_description,
            pc_requires = pcRequires,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 5),
            shared = isShared,
            static_define = "LZMA_API_STATIC",
            hdr_inc = cfgInc,
            find_deps = findDeps,
            link_libraries = linkTargets,
        })
    end
end

return M
