local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-unistr-titlecase",
        component = "common",
        lib_name = "icu_uc_unistr_titlecase",
        sources = { "common/unistr_titlecase_brkiter.cpp", "common/ustrtrns.cpp" },
        cmake_package = "ICUUcUnistrTitlecase",
        cmake_target = "ICU::uc_unistr_titlecase",
        pc_name = "icu-uc-unistr-2",
        description = "Atomic ICU4C Common unit uc-unistr-titlecase",
    }),
}
