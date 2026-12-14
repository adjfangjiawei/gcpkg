local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "benchmark_main",
        sources = { "benchmark_main.cc" },
        cmake_package = "benchmarkMain",
        cmake_target = "benchmark::benchmark_main",
        pc_name = "benchmark-main",
        description = "Google Benchmark default main() atom",
    }),
}
