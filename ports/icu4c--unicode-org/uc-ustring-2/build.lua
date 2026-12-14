local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-ustring-2",
        component = "common",
        lib_name = "icu_uc_ustring_2",
        sources = { "common/ustrcase.cpp", "common/ustrcase_locale.cpp", "common/ustrenum.cpp", "common/ustrfmt.cpp", "common/ustring.cpp" },
        cmake_package = "ICUUcUstring2",
        cmake_target = "ICU::uc_ustring_2",
        pc_name = "icu-uc-ustring-2",
        description = "Atomic ICU4C Common unit uc-ustring-2",
    }),
}
