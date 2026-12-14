local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "io-scanf",
        component = "io",
        lib_name = "icu_io_scanf",
        sources = { "io/sscanf.cpp", "io/uscanf.cpp", "io/uscanf_p.cpp", "io/ustream.cpp" },
        cmake_package = "ICUIoScanf",
        cmake_target = "ICU::io_scanf",
        pc_name = "icu-io-scanf",
        description = "Atomic ICU4C I/O unit io-scanf",
    }),
}
