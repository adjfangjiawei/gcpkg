local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "io-printf",
        component = "io",
        lib_name = "icu_io_printf",
        sources = { "io/sprintf.cpp", "io/uprintf.cpp", "io/uprntf_p.cpp", "io/ustdio.cpp" },
        cmake_package = "ICUIoPrintf",
        cmake_target = "ICU::io_printf",
        pc_name = "icu-io-printf",
        description = "Atomic ICU4C I/O unit io-printf",
    }),
}
