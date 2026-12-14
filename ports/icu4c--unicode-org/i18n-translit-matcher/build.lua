local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-translit-matcher",
        component = "i18n",
        lib_name = "icu_i18n_translit_matcher",
        sources = { "i18n/remtrans.cpp", "i18n/repattrn.cpp", "i18n/strmatch.cpp", "i18n/strrepl.cpp", "i18n/titletrn.cpp" },
        cmake_package = "ICUI18nTranslitMatcher",
        cmake_target = "ICU::i18n_translit_matcher",
        pc_name = "icu-i18n-translit-4",
        description = "Atomic ICU4C i18n unit i18n-translit-matcher",
    }),
}
