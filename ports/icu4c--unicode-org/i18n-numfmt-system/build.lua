local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-numfmt-system",
        component = "i18n",
        lib_name = "icu_i18n_numfmt_system",
        sources = { "i18n/unumsys.cpp", "i18n/winnmfmt.cpp" },
        cmake_package = "ICUI18nNumfmtSystem",
        cmake_target = "ICU::i18n_numfmt_system",
        pc_name = "icu-i18n-numrange-3",
        description = "Atomic ICU4C i18n unit i18n-numfmt-system",
    }),
}
