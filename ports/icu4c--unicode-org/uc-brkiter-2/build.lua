local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-brkiter-2",
        component = "common",
        lib_name = "icu_uc_brkiter_2",
        sources = { "common/lstmbe.cpp", "common/mlbe.cpp", "common/rbbi.cpp", "common/rbbi_cache.cpp", "common/rbbidata.cpp" },
        cmake_package = "ICUUcBrkiter2",
        cmake_target = "ICU::uc_brkiter_2",
        pc_name = "icu-uc-brkiter-2",
        description = "Atomic ICU4C Common unit uc-brkiter-2",
    }),
}
