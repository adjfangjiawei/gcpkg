-- ports/benchmark--google -- Atomic core `libbenchmark` build via plugins/systems/cc
-- (`libbenchmark_main` split atomically to `ports/benchmark--google/main`;
-- ZERO official CMake, ZERO `/usr/lib/llvm-23/bin/FileCheck`, ZERO `/usr/bin/pkg-config` leaks!).
local util = require("gcpkg.util")

local CORE_SOURCES = {
    "benchmark.cc",
    "benchmark_api_internal.cc",
    "benchmark_name.cc",
    "benchmark_register.cc",
    "benchmark_runner.cc",
    "check.cc",
    "colorprint.cc",
    "commandlineflags.cc",
    "complexity.cc",
    "console_reporter.cc",
    "counter.cc",
    "csv_reporter.cc",
    "json_reporter.cc",
    "perf_counters.cc",
    "reporter.cc",
    "statistics.cc",
    "string_util.cc",
    "sysinfo.cc",
    "timers.cc",
}

return {
    build = function(ctx)
        local fs = ctx.fs
        if ctx.mode ~= "source" then
            local ch = ctx.use("plugins/channels/" .. ctx.mode)
            return ch.install(ctx, ctx.mode_def.channel)
        end
        local acq = ctx.use("plugins/acquire/source-acquire")
        local cc = ctx.use("plugins/systems/cc")
        local pc = ctx.has("plugins/toolchain/pkgconfig") and ctx.use("plugins/toolchain/pkgconfig") or nil
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })

        local incDst = util.join(ctx.prefix, "include")
        local libDir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incDst)
        fs.mkdirs(libDir)
        fs.copy_tree(util.join(srcDir, "include"), incDst)

        local isShared = (ctx.features and ctx.features.shared == true)
        local defs = { "HAVE_STD_REGEX" }
        if ctx.os ~= "windows" then
            defs[#defs + 1] = "HAVE_POSIX_REGEX"
            defs[#defs + 1] = "HAVE_STEADY_CLOCK"
        end
        if not isShared then
            defs[#defs + 1] = "BENCHMARK_STATIC_DEFINE"
        end

        local sources = {}
        for _, fn in ipairs(CORE_SOURCES) do
            local p = util.join(srcDir, "src", fn)
            if fs.isfile(p) then sources[#sources + 1] = p end
        end

        cc.build_library(ctx, {
            name = "benchmark",
            cxx = true,
            std = "c++17",
            sources = sources,
            includes = { util.join(srcDir, "include"), util.join(srcDir, "src") },
            defines = defs,
            libs = (ctx.os ~= "windows") and { "pthread" } or { "shlwapi" },
            shared = isShared,
            output_dir = libDir,
            version = ctx.version,
        })

        if pc then
            pc.write_pc({
                prefix = ctx.prefix,
                name = "benchmark",
                version = ctx.version,
                description = "Google microbenchmark support library (core libbenchmark)",
                libs = { "benchmark" },
                libs_private = (ctx.os ~= "windows") and { "-lpthread" } or {},
                cflags = isShared and "-I${includedir}" or "-I${includedir} -DBENCHMARK_STATIC_DEFINE",
            })
        end

        local cmakeDir = util.join(libDir, "cmake", "benchmark")
        fs.mkdirs(cmakeDir)
        local libExt = isShared and ((ctx.os == "macos") and ".dylib" or ((ctx.os == "windows") and ".dll" or ".so")) or ".a"
        fs.write(util.join(cmakeDir, "benchmarkConfig.cmake"), string.format([[
get_filename_component(_bm_prefix "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
if(NOT TARGET benchmark::benchmark)
  add_library(benchmark::benchmark %s IMPORTED)
  set_target_properties(benchmark::benchmark PROPERTIES
    IMPORTED_LOCATION "${_bm_prefix}/lib/libbenchmark%s"
    INTERFACE_INCLUDE_DIRECTORIES "${_bm_prefix}/include"
  )
endif()
]], isShared and "SHARED" or "STATIC", libExt))

        return {
            scope = "store",
            portable = true,
            linkage = isShared and "shared" or "static",
            includes = { incDst },
            libdirs = { libDir },
            libs = { "benchmark" },
            link_flags = (ctx.os ~= "windows") and { "-lpthread" } or {},
            binaries = {},
        }
    end,
}
