local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-numparse-validators",
        component = "i18n",
        lib_name = "icu_i18n_numparse_validators",
        sources = { "i18n/numparse_parsednumber.cpp", "i18n/numparse_scientific.cpp", "i18n/numparse_symbols.cpp", "i18n/numparse_validators.cpp" },
        cmake_package = "ICUI18nNumparseValidators",
        cmake_target = "ICU::i18n_numparse_validators",
        pc_name = "icu-i18n-numparse-2",
        description = "Atomic ICU4C i18n unit i18n-numparse-validators",
    }),
}
