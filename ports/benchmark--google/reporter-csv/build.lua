local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "benchmark_reporter_csv",
        sources = { "csv_reporter.cc" },
        cmake_package = "benchmarkReporterCsv",
        cmake_target = "benchmark::reporter_csv",
        pc_name = "benchmark-reporter-csv",
        description = "Google Benchmark CSV reporter atom",
    }),
}
