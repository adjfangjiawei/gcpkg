local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-datefmt-pattern",
        component = "i18n",
        lib_name = "icu_i18n_datefmt_pattern",
        sources = { "i18n/dtptngen.cpp", "i18n/reldatefmt.cpp", "i18n/reldtfmt.cpp", "i18n/smpdtfmt.cpp", "i18n/smpdtfst.cpp" },
        cmake_package = "ICUI18nDatefmtPattern",
        cmake_target = "ICU::i18n_datefmt_pattern",
        pc_name = "icu-i18n-datefmt-2",
        description = "Atomic ICU4C i18n unit i18n-datefmt-pattern",
    }),
}
