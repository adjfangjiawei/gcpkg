local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-locale-3",
        component = "common",
        lib_name = "icu_uc_locale_3",
        sources = { "common/loclikelysubtags.cpp", "common/locmap.cpp", "common/locresdata.cpp", "common/locutil.cpp", "common/lsr.cpp" },
        cmake_package = "ICUUcLocale3",
        cmake_target = "ICU::uc_locale_3",
        pc_name = "icu-uc-locale-3",
        description = "Atomic ICU4C Common unit uc-locale-3",
    }),
}
