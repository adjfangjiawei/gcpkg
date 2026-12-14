local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-unistr-core",
        component = "common",
        lib_name = "icu_uc_unistr_core",
        sources = { "common/unistr.cpp", "common/unistr_case.cpp", "common/unistr_case_locale.cpp", "common/unistr_cnv.cpp", "common/unistr_props.cpp" },
        cmake_package = "ICUUcUnistrCore",
        cmake_target = "ICU::uc_unistr_core",
        pc_name = "icu-uc-unistr-1",
        description = "Atomic ICU4C Common unit uc-unistr-core",
    }),
}
