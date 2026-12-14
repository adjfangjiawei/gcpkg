local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "benchmark_sysinfo",
        sources = { "sysinfo.cc", "timers.cc", "perf_counters.cc" },
        cmake_package = "benchmarkSysinfo",
        cmake_target = "benchmark::sysinfo",
        pc_name = "benchmark-sysinfo",
        description = "Google Benchmark sysinfo, timers & perf_counters atom",
    }),
}
