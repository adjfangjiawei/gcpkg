local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-translit-compound",
        component = "i18n",
        lib_name = "icu_i18n_translit_compound",
        sources = { "i18n/anytrans.cpp", "i18n/brktrans.cpp", "i18n/casetrn.cpp", "i18n/cpdtrans.cpp", "i18n/esctrn.cpp" },
        cmake_package = "ICUI18nTranslitCompound",
        cmake_target = "ICU::i18n_translit_compound",
        pc_name = "icu-i18n-translit-1",
        description = "Atomic ICU4C i18n unit i18n-translit-compound",
    }),
}
