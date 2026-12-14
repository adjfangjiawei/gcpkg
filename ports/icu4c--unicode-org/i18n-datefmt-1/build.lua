local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-datefmt-1",
        component = "i18n",
        lib_name = "icu_i18n_datefmt_1",
        sources = { "i18n/datefmt.cpp", "i18n/dayperiodrules.cpp", "i18n/dtfmtsym.cpp", "i18n/dtitvfmt.cpp", "i18n/dtitvinf.cpp" },
        cmake_package = "ICUI18nDatefmt1",
        cmake_target = "ICU::i18n_datefmt_1",
        pc_name = "icu-i18n-datefmt-1",
        description = "Atomic ICU4C i18n unit i18n-datefmt-1",
    }),
}
