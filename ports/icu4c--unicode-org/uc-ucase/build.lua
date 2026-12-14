local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-ucase",
        component = "common",
        lib_name = "icu_uc_ucase",
        sources = { "common/ucase.cpp", "common/ucasemap.cpp", "common/ucasemap_titlecase_brkiter.cpp" },
        cmake_package = "ICUUcUcase",
        cmake_target = "ICU::uc_ucase",
        pc_name = "icu-uc-ucase",
        description = "Atomic ICU4C Common unit uc-ucase",
    }),
}
