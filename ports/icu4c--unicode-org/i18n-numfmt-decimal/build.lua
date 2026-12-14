local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-numfmt-decimal",
        component = "i18n",
        lib_name = "icu_i18n_numfmt_decimal",
        sources = { "i18n/compactdecimalformat.cpp", "i18n/dcfmtsym.cpp", "i18n/decimfmt.cpp", "i18n/numfmt.cpp", "i18n/numrange_capi.cpp" },
        cmake_package = "ICUI18nNumfmtDecimal",
        cmake_target = "ICU::i18n_numfmt_decimal",
        pc_name = "icu-i18n-numrange-1",
        description = "Atomic ICU4C i18n unit i18n-numfmt-decimal",
    }),
}
