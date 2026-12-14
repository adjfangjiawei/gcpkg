local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-datefmt-capi",
        component = "i18n",
        lib_name = "icu_i18n_datefmt_capi",
        sources = { "i18n/udat.cpp", "i18n/udateintervalformat.cpp", "i18n/udatpg.cpp", "i18n/windtfmt.cpp" },
        cmake_package = "ICUI18nDatefmtCapi",
        cmake_target = "ICU::i18n_datefmt_capi",
        pc_name = "icu-i18n-datefmt-3",
        description = "Atomic ICU4C i18n unit i18n-datefmt-capi",
    }),
}
