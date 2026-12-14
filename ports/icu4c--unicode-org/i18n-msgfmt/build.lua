local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-msgfmt",
        component = "i18n",
        lib_name = "icu_i18n_msgfmt",
        sources = { "i18n/msgfmt.cpp", "i18n/umsg.cpp" },
        cmake_package = "ICUI18nMsgfmt",
        cmake_target = "ICU::i18n_msgfmt",
        pc_name = "icu-i18n-msgfmt",
        description = "Atomic ICU4C i18n unit i18n-msgfmt",
    }),
}
