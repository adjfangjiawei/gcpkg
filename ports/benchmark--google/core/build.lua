local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "benchmark_core",
        sources = { "benchmark.cc", "benchmark_api_internal.cc", "benchmark_name.cc", "benchmark_register.cc", "benchmark_runner.cc" },
        cmake_package = "benchmarkCore",
        cmake_target = "benchmark::core",
        pc_name = "benchmark-core",
        description = "Google Benchmark registration & runner core atom",
    }),
}
