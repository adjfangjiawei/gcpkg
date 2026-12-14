local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-brkiter-3",
        component = "common",
        lib_name = "icu_uc_brkiter_3",
        sources = { "common/rbbinode.cpp", "common/rbbirb.cpp", "common/rbbiscan.cpp", "common/rbbisetb.cpp", "common/rbbistbl.cpp" },
        cmake_package = "ICUUcBrkiter3",
        cmake_target = "ICU::uc_brkiter_3",
        pc_name = "icu-uc-brkiter-3",
        description = "Atomic ICU4C Common unit uc-brkiter-3",
    }),
}
