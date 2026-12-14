local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-timezone-3",
        component = "i18n",
        lib_name = "icu_i18n_timezone_3",
        sources = { "i18n/tzrule.cpp", "i18n/tztrans.cpp", "i18n/utmscale.cpp", "i18n/vtzone.cpp", "i18n/vzone.cpp" },
        cmake_package = "ICUI18nTimezone3",
        cmake_target = "ICU::i18n_timezone_3",
        pc_name = "icu-i18n-timezone-3",
        description = "Atomic ICU4C i18n unit i18n-timezone-3",
    }),
}
