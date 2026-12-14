local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-numparse-core",
        component = "i18n",
        lib_name = "icu_i18n_numparse_core",
        sources = { "i18n/numparse_affixes.cpp", "i18n/numparse_compositions.cpp", "i18n/numparse_currency.cpp", "i18n/numparse_decimal.cpp", "i18n/numparse_impl.cpp" },
        cmake_package = "ICUI18nNumparseCore",
        cmake_target = "ICU::i18n_numparse_core",
        pc_name = "icu-i18n-numparse-1",
        description = "Atomic ICU4C i18n unit i18n-numparse-core",
    }),
}
