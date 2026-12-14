local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "benchmark_reporter_console",
        sources = { "console_reporter.cc" },
        cmake_package = "benchmarkReporterConsole",
        cmake_target = "benchmark::reporter_console",
        pc_name = "benchmark-reporter-console",
        description = "Google Benchmark console reporter atom",
    }),
}
