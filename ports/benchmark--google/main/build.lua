-- ports/benchmark--google/main -- Atomic `libbenchmark_main` sub-port (compiles ONLY src/benchmark_main.cc).
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local fs = ctx.fs
        local acq = ctx.use("plugins/acquire/source-acquire")
        local cc = ctx.use("plugins/systems/cc")
        local pc = ctx.has("plugins/toolchain/pkgconfig") and ctx.use("plugins/toolchain/pkgconfig") or nil
        local coreDep = ctx.dep("ports/benchmark--google")
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })

        local libDir = util.join(ctx.prefix, "lib")
        fs.mkdirs(libDir)
        local isShared = (ctx.features and ctx.features.shared == true)
        local depIncs = coreDep and coreDep.includes or { util.join(srcDir, "include") }
        local depLibdirs = coreDep and coreDep.libdirs or {}

        cc.build_library(ctx, {
            name = "benchmark_main",
            cxx = true,
            std = "c++17",
            sources = { util.join(srcDir, "src", "benchmark_main.cc") },
            includes = depIncs,
            libdirs = depLibdirs,
            libs = { "benchmark" },
            defines = isShared and {} or { "BENCHMARK_STATIC_DEFINE" },
            shared = isShared,
            output_dir = libDir,
            version = ctx.version,
        })

        if pc then
            pc.write_pc({
                prefix = ctx.prefix,
                name = "benchmark_main",
                version = ctx.version,
                description = "Google Benchmark default main() library",
                requires = { "benchmark" },
                libs = { "benchmark_main" },
            })
        end

        return {
            scope = "store",
            portable = true,
            linkage = isShared and "shared" or "static",
            includes = {},
            libdirs = { libDir },
            libs = { "benchmark_main" },
            binaries = {},
        }
    end,
}
