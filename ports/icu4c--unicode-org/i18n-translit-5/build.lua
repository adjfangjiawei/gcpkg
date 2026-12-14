local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-translit-5",
        component = "i18n",
        lib_name = "icu_i18n_translit_5",
        sources = { "i18n/tolowtrn.cpp", "i18n/toupptrn.cpp", "i18n/translit.cpp", "i18n/transreg.cpp", "i18n/tridpars.cpp" },
        cmake_package = "ICUI18nTranslit5",
        cmake_target = "ICU::i18n_translit_5",
        pc_name = "icu-i18n-translit-5",
        description = "Atomic ICU4C i18n unit i18n-translit-5",
    }),
}
