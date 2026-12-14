local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "benchmark_reporter_json",
        sources = { "json_reporter.cc" },
        cmake_package = "benchmarkReporterJson",
        cmake_target = "benchmark::reporter_json",
        pc_name = "benchmark-reporter-json",
        description = "Google Benchmark JSON reporter atom",
    }),
}
