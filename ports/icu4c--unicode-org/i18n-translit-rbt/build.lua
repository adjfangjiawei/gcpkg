local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-translit-rbt",
        component = "i18n",
        lib_name = "icu_i18n_translit_rbt",
        sources = { "i18n/rbt.cpp", "i18n/rbt_data.cpp", "i18n/rbt_pars.cpp", "i18n/rbt_rule.cpp", "i18n/rbt_set.cpp" },
        cmake_package = "ICUI18nTranslitRbt",
        cmake_target = "ICU::i18n_translit_rbt",
        pc_name = "icu-i18n-translit-3",
        description = "Atomic ICU4C i18n unit i18n-translit-rbt",
    }),
}
