local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-locale-subtags",
        component = "common",
        lib_name = "icu_uc_locale_subtags",
        sources = { "common/loclikelysubtags.cpp", "common/locmap.cpp", "common/locresdata.cpp", "common/locutil.cpp", "common/lsr.cpp" },
        cmake_package = "ICUUcLocaleSubtags",
        cmake_target = "ICU::uc_locale_subtags",
        pc_name = "icu-uc-locale-3",
        description = "Atomic ICU4C Common unit uc-locale-subtags",
    }),
}
