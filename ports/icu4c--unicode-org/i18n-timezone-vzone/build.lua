local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-timezone-vzone",
        component = "i18n",
        lib_name = "icu_i18n_timezone_vzone",
        sources = { "i18n/tzrule.cpp", "i18n/tztrans.cpp", "i18n/utmscale.cpp", "i18n/vtzone.cpp", "i18n/vzone.cpp" },
        cmake_package = "ICUI18nTimezoneVzone",
        cmake_target = "ICU::i18n_timezone_vzone",
        pc_name = "icu-i18n-timezone-3",
        description = "Atomic ICU4C i18n unit i18n-timezone-vzone",
    }),
}
