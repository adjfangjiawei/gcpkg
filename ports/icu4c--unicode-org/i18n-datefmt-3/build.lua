local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-datefmt-3",
        component = "i18n",
        lib_name = "icu_i18n_datefmt_3",
        sources = { "i18n/udat.cpp", "i18n/udateintervalformat.cpp", "i18n/udatpg.cpp", "i18n/windtfmt.cpp" },
        cmake_package = "ICUI18nDatefmt3",
        cmake_target = "ICU::i18n_datefmt_3",
        pc_name = "icu-i18n-datefmt-3",
        description = "Atomic ICU4C i18n unit i18n-datefmt-3",
    }),
}
