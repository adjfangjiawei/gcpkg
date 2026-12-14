local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-numrange-1",
        component = "i18n",
        lib_name = "icu_i18n_numrange_1",
        sources = { "i18n/compactdecimalformat.cpp", "i18n/dcfmtsym.cpp", "i18n/decimfmt.cpp", "i18n/numfmt.cpp", "i18n/numrange_capi.cpp" },
        cmake_package = "ICUI18nNumrange1",
        cmake_target = "ICU::i18n_numrange_1",
        pc_name = "icu-i18n-numrange-1",
        description = "Atomic ICU4C i18n unit i18n-numrange-1",
    }),
}
