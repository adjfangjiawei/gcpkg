local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-number-core-1",
        component = "i18n",
        lib_name = "icu_i18n_number_core_1",
        sources = { "i18n/number_affixutils.cpp", "i18n/number_asformat.cpp", "i18n/number_capi.cpp", "i18n/number_compact.cpp", "i18n/number_currencysymbols.cpp" },
        cmake_package = "ICUI18nNumberCore1",
        cmake_target = "ICU::i18n_number_core_1",
        pc_name = "icu-i18n-number-core-1",
        description = "Atomic ICU4C i18n unit i18n-number-core-1",
    }),
}
