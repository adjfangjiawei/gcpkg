local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-numrange-3",
        component = "i18n",
        lib_name = "icu_i18n_numrange_3",
        sources = { "i18n/unumsys.cpp", "i18n/winnmfmt.cpp" },
        cmake_package = "ICUI18nNumrange3",
        cmake_target = "ICU::i18n_numrange_3",
        pc_name = "icu-i18n-numrange-3",
        description = "Atomic ICU4C i18n unit i18n-numrange-3",
    }),
}
