local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-unistr-1",
        component = "common",
        lib_name = "icu_uc_unistr_1",
        sources = { "common/unistr.cpp", "common/unistr_case.cpp", "common/unistr_case_locale.cpp", "common/unistr_cnv.cpp", "common/unistr_props.cpp" },
        cmake_package = "ICUUcUnistr1",
        cmake_target = "ICU::uc_unistr_1",
        pc_name = "icu-uc-unistr-1",
        description = "Atomic ICU4C Common unit uc-unistr-1",
    }),
}
