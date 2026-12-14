local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-number-decimal",
        component = "i18n",
        lib_name = "icu_i18n_number_decimal",
        sources = { "i18n/number_decimalquantity.cpp", "i18n/number_decimfmtprops.cpp", "i18n/number_fluent.cpp", "i18n/number_formatimpl.cpp", "i18n/number_grouping.cpp" },
        cmake_package = "ICUI18nNumberDecimal",
        cmake_target = "ICU::i18n_number_decimal",
        pc_name = "icu-i18n-number-core-2",
        description = "Atomic ICU4C i18n unit i18n-number-decimal",
    }),
}
