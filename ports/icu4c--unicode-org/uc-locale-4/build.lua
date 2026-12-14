local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-locale-4",
        component = "common",
        lib_name = "icu_uc_locale_4",
        sources = { "common/uloc.cpp", "common/uloc_keytype.cpp", "common/uloc_tag.cpp", "common/ulocale.cpp", "common/ulocbuilder.cpp" },
        cmake_package = "ICUUcLocale4",
        cmake_target = "ICU::uc_locale_4",
        pc_name = "icu-uc-locale-4",
        description = "Atomic ICU4C Common unit uc-locale-4",
    }),
}
