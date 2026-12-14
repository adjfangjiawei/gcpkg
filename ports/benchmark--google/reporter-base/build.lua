local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "benchmark_reporter_base",
        sources = { "reporter.cc" },
        cmake_package = "benchmarkReporterBase",
        cmake_target = "benchmark::reporter_base",
        pc_name = "benchmark-reporter-base",
        description = "Google Benchmark reporter base atom",
    }),
}
