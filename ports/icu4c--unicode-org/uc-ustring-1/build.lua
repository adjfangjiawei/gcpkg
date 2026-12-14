local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-ustring-1",
        component = "common",
        lib_name = "icu_uc_ustring_1",
        sources = { "common/dtintrv.cpp", "common/pluralmap.cpp", "common/ustr_cnv.cpp", "common/ustr_titlecase_brkiter.cpp", "common/ustr_wcs.cpp" },
        cmake_package = "ICUUcUstring1",
        cmake_target = "ICU::uc_ustring_1",
        pc_name = "icu-uc-ustring-1",
        description = "Atomic ICU4C Common unit uc-ustring-1",
    }),
}
