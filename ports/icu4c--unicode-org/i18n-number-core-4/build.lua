local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-number-core-4",
        component = "i18n",
        lib_name = "icu_i18n_number_core_4",
        sources = { "i18n/number_notation.cpp", "i18n/number_output.cpp", "i18n/number_padding.cpp", "i18n/number_patternmodifier.cpp", "i18n/number_patternstring.cpp" },
        cmake_package = "ICUI18nNumberCore4",
        cmake_target = "ICU::i18n_number_core_4",
        pc_name = "icu-i18n-number-core-4",
        description = "Atomic ICU4C i18n unit i18n-number-core-4",
    }),
}
