local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "io-core",
        component = "io",
        lib_name = "icu_io_core",
        sources = { "io/locbund.cpp", "io/ucln_io.cpp", "io/ufile.cpp", "io/ufmt_cmn.cpp" },
        cmake_package = "ICUIoCore",
        cmake_target = "ICU::io_core",
        pc_name = "icu-io-core",
        description = "Atomic ICU4C I/O unit io-core",
    }),
}
