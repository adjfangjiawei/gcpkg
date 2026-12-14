local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-translit-6",
        component = "i18n",
        lib_name = "icu_i18n_translit_6",
        sources = { "i18n/unesctrn.cpp", "i18n/uni2name.cpp", "i18n/utrans.cpp", "i18n/ztrans.cpp" },
        cmake_package = "ICUI18nTranslit6",
        cmake_target = "ICU::i18n_translit_6",
        pc_name = "icu-i18n-translit-6",
        description = "Atomic ICU4C i18n unit i18n-translit-6",
    }),
}
