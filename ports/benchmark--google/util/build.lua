local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "benchmark_util",
        sources = { "check.cc", "colorprint.cc", "commandlineflags.cc", "string_util.cc" },
        cmake_package = "benchmarkUtil",
        cmake_target = "benchmark::util",
        pc_name = "benchmark-util",
        description = "Google Benchmark CLI flags & string utilities atom",
    }),
}
