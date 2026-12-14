local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-brkiter-capi",
        component = "common",
        lib_name = "icu_uc_brkiter_capi",
        sources = { "common/rbbitblb.cpp", "common/ubrk.cpp" },
        cmake_package = "ICUUcBrkiterCapi",
        cmake_target = "ICU::uc_brkiter_capi",
        pc_name = "icu-uc-brkiter-4",
        description = "Atomic ICU4C Common unit uc-brkiter-capi",
    }),
}
