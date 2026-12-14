-- Shared atomic factory for `ports/benchmark--google/*` (v1.10.0).
-- Zero official CMake configure, every functional atom compiles <= 5 source files:
--   headers (0), util (4), sysinfo (3), stats (3),
--   reporter-base (1), reporter-console (1), reporter-json (1), reporter-csv (1),
--   core (5), main (1), + thin zero-recompile umbrella `ports/benchmark--google`.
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
        libs = { "-l" .. opts.lib_name },
        libs_private = (prof.os ~= "windows") and { "-lpthread" } or {},
        cflags = isShared and "-I${includedir}" or "-I${includedir} -DBENCHMARK_STATIC_DEFINE",
    })
    local incs = {}
    if opts.hdr_inc then incs[#incs + 1] = opts.hdr_inc end
    return {
        includes = incs,
        libdirs = { util.join(ctx.prefix, "lib") },
        libs = { opts.lib_name },
        link_flags = (prof.os ~= "windows") and { "-lpthread" } or {},
        linkage = isShared and "shared" or "static",
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", opts.cmake_package) },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
    }
end

function M.build_headers(ctx)
    local recipe = ctx.use("plugins/recipe")
    local fs = ctx.fs
    local src = recipe.acquire_source(ctx)
    local incDst = util.join(ctx.prefix, "include")
    fs.mkdirs(incDst)
    fs.copy_tree(util.join(src, "include"), incDst)
    local atomic = recipe.atomic
    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = "benchmarkHeaders",
        target = "benchmark::headers",
        version = ctx.version,
        kind = "INTERFACE",
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = "benchmark-headers",
        description = "Canonical public headers for Google Benchmark",
        version = ctx.version,
        libs = {},
    })
    return {
        includes = { incDst },
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", "benchmarkHeaders") },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
        exports_link_artifacts = false,
    }
end

function M.build_unit(cfg)
    return function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local src = recipe.acquire_source(ctx)
        local hdrDep = assert(ctx.dep("ports/benchmark--google/headers"), "missing ports/benchmark--google/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local sources = {}
        for _, fn in ipairs(cfg.sources or {}) do
            local p = util.join(src, "src", fn)
            if ctx.fs.isfile(p) then sources[#sources + 1] = p end
        end
        local defs = { "HAVE_STD_REGEX" }
        if prof.os ~= "windows" then
            defs[#defs + 1] = "HAVE_POSIX_REGEX"
            defs[#defs + 1] = "HAVE_STEADY_CLOCK"
        end
        if not isShared then defs[#defs + 1] = "BENCHMARK_STATIC_DEFINE" end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.build_atomic_lib(ctx, {
            lib_name = cfg.lib_name,
            sources = sources,
            include_dirs = { hdrInc, util.join(src, "src") },
            defines = defs,
            compile_options = { "-std=c++17" },
            link_libraries = (prof.os ~= "windows") and { "pthread" } or { "shlwapi" },
            shared = isShared,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 1),
            languages = "CXX",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return M.export_lib_metadata(ctx, atomic, prof, {
            lib_name = cfg.lib_name,
            cmake_package = cfg.cmake_package,
            cmake_target = cfg.cmake_target,
            pc_name = cfg.pc_name,
            pc_description = cfg.description,
            pc_requires = { "benchmark-headers" },
            version = verInfo.version,
            soversion = tostring(verInfo.major or 1),
            shared = isShared,
            hdr_inc = hdrInc,
            find_deps = {
                { package = "benchmarkHeaders", key = hdrDep.key, target = "benchmark::headers" },
            },
            link_libraries = { "benchmark::headers" },
        })
    end
end

return M
