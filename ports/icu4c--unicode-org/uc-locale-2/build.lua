local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-locale-2",
        component = "common",
        lib_name = "icu_uc_locale_2",
        sources = { "common/locdispnames.cpp", "common/locdistance.cpp", "common/locdspnm.cpp", "common/locid.cpp", "common/loclikely.cpp" },
        cmake_package = "ICUUcLocale2",
        cmake_target = "ICU::uc_locale_2",
        pc_name = "icu-uc-locale-2",
        description = "Atomic ICU4C Common unit uc-locale-2",
    }),
}
