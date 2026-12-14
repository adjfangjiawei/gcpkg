local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-number-core-5",
        component = "i18n",
        lib_name = "icu_i18n_number_core_5",
        sources = { "i18n/number_rounding.cpp", "i18n/number_scientific.cpp", "i18n/number_simple.cpp", "i18n/number_skeletons.cpp", "i18n/number_symbolswrapper.cpp" },
        cmake_package = "ICUI18nNumberCore5",
        cmake_target = "ICU::i18n_number_core_5",
        pc_name = "icu-i18n-number-core-5",
        description = "Atomic ICU4C i18n unit i18n-number-core-5",
    }),
}
