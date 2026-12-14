local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-number-core-2",
        component = "i18n",
        lib_name = "icu_i18n_number_core_2",
        sources = { "i18n/number_decimalquantity.cpp", "i18n/number_decimfmtprops.cpp", "i18n/number_fluent.cpp", "i18n/number_formatimpl.cpp", "i18n/number_grouping.cpp" },
        cmake_package = "ICUI18nNumberCore2",
        cmake_target = "ICU::i18n_number_core_2",
        pc_name = "icu-i18n-number-core-2",
        description = "Atomic ICU4C i18n unit i18n-number-core-2",
    }),
}
