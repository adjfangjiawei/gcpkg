local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-number-prefs",
        component = "i18n",
        lib_name = "icu_i18n_number_prefs",
        sources = { "i18n/number_usageprefs.cpp", "i18n/number_utils.cpp" },
        cmake_package = "ICUI18nNumberPrefs",
        cmake_target = "ICU::i18n_number_prefs",
        pc_name = "icu-i18n-number-core-6",
        description = "Atomic ICU4C i18n unit i18n-number-prefs",
    }),
}
