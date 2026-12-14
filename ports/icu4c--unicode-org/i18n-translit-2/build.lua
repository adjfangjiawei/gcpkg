local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-translit-2",
        component = "i18n",
        lib_name = "icu_i18n_translit_2",
        sources = { "i18n/funcrepl.cpp", "i18n/name2uni.cpp", "i18n/nortrans.cpp", "i18n/nultrans.cpp", "i18n/quant.cpp" },
        cmake_package = "ICUI18nTranslit2",
        cmake_target = "ICU::i18n_translit_2",
        pc_name = "icu-i18n-translit-2",
        description = "Atomic ICU4C i18n unit i18n-translit-2",
    }),
}
