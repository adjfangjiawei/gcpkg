local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-number-modifiers",
        component = "i18n",
        lib_name = "icu_i18n_number_modifiers",
        sources = { "i18n/number_integerwidth.cpp", "i18n/number_longnames.cpp", "i18n/number_mapper.cpp", "i18n/number_modifiers.cpp", "i18n/number_multiplier.cpp" },
        cmake_package = "ICUI18nNumberModifiers",
        cmake_target = "ICU::i18n_number_modifiers",
        pc_name = "icu-i18n-number-core-3",
        description = "Atomic ICU4C i18n unit i18n-number-modifiers",
    }),
}
