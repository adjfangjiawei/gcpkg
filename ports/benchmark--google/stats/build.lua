local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "benchmark_stats",
        sources = { "complexity.cc", "counter.cc", "statistics.cc" },
        cmake_package = "benchmarkStats",
        cmake_target = "benchmark::stats",
        pc_name = "benchmark-stats",
        description = "Google Benchmark statistics, counters & complexity atom",
    }),
}
