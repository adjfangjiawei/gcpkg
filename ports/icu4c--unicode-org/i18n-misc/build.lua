local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-misc",
        component = "i18n",
        lib_name = "icu_i18n_misc",
        sources = { "i18n/zrule.cpp" },
        cmake_package = "ICUI18nMisc",
        cmake_target = "ICU::i18n_misc",
        pc_name = "icu-i18n-misc",
        description = "Atomic ICU4C i18n unit i18n-misc",
    }),
}
