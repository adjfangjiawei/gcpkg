local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-brkiter-compiler",
        component = "common",
        lib_name = "icu_uc_brkiter_compiler",
        sources = { "common/rbbinode.cpp", "common/rbbirb.cpp", "common/rbbiscan.cpp", "common/rbbisetb.cpp", "common/rbbistbl.cpp" },
        cmake_package = "ICUUcBrkiterCompiler",
        cmake_target = "ICU::uc_brkiter_compiler",
        pc_name = "icu-uc-brkiter-3",
        description = "Atomic ICU4C Common unit uc-brkiter-compiler",
    }),
}
