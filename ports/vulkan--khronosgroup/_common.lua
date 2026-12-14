-- Shared atomic factory for `ports/vulkan--khronosgroup/*` (vulkan-sdk-1.4.363.0).
-- ZERO official CMake configure, ZERO vendored `cJSON.c` (json atom strictly consumes
-- `ports/cjson--davegamble/core`), every functional atom compiles <= 4 C source files!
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
    local sover = tostring(opts.soversion or 1)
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
        libs_private = (prof.os ~= "windows") and { "-ldl", "-lpthread", "-lm" } or {},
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

function M.common_defines(prof)
    local defs = {
        "LOADER_ENABLE_LINUX_SORT=1",
        'FALLBACK_CONFIG_DIRS="/etc/xdg"',
        'FALLBACK_DATA_DIRS="/usr/local/share:/usr/share"',
        'SYSCONFDIR="/etc"',
        "VK_LOADER_LAYERS_ENABLE_ALL=1",
    }
    if prof.os ~= "windows" then
        defs[#defs + 1] = "_GNU_SOURCE"
        defs[#defs + 1] = "HAVE_ALLOCA_H=1"
        defs[#defs + 1] = "HAVE_SECURE_GETENV=1"
    end
    return defs
end

function M.build_unit(cfg)
    return function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local src = recipe.acquire_source(ctx)
        local hdrDep = assert(ctx.dep("ports/vulkan--khronosgroup/headers"), "missing ports/vulkan--khronosgroup/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local loaderDir = util.join(src, "loader")
        local rawList = (type(cfg.sources) == "function") and cfg.sources(prof) or (cfg.sources or {})
        local sources = {}
        for _, rel in ipairs(rawList) do
            local p = util.join(loaderDir, rel)
            if ctx.fs.isfile(p) then sources[#sources + 1] = p end
        end

        local incDirs = { hdrInc, loaderDir, util.join(loaderDir, "generated") }
        local linkLibs = {}
        if cfg.use_cjson then
            local cjDep = assert(ctx.dep("ports/cjson--davegamble/core"), "missing ports/cjson--davegamble/core")
            for _, d in ipairs(cjDep.includes or {}) do incDirs[#incDirs + 1] = d end
            local cjLib = atomic.find_dep_lib(cjDep, { "cjson", "cjson_core" })
            if cjLib then linkLibs[#linkLibs + 1] = cjLib end
        end
        if prof.os ~= "windows" then
            linkLibs[#linkLibs + 1] = "dl"
            linkLibs[#linkLibs + 1] = "pthread"
            linkLibs[#linkLibs + 1] = "m"
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.build_atomic_lib(ctx, {
            lib_name = cfg.lib_name,
            sources = sources,
            include_dirs = incDirs,
            defines = M.common_defines(prof),
            link_libraries = linkLibs,
            shared = isShared,
            version = verInfo.version,
            soversion = "1",
            languages = "C",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return M.export_lib_metadata(ctx, atomic, prof, {
            lib_name = cfg.lib_name,
            cmake_package = cfg.cmake_package,
            cmake_target = cfg.cmake_target,
            pc_name = cfg.pc_name,
            pc_description = cfg.description,
            version = verInfo.version,
            soversion = "1",
            shared = isShared,
            hdr_inc = hdrInc,
        })
    end
end

return M
