local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-plural-2",
        component = "i18n",
        lib_name = "icu_i18n_plural_2",
        sources = { "i18n/selfmt.cpp", "i18n/standardplural.cpp", "i18n/upluralrules.cpp" },
        cmake_package = "ICUI18nPlural2",
        cmake_target = "ICU::i18n_plural_2",
        pc_name = "icu-i18n-plural-2",
        description = "Atomic ICU4C i18n unit i18n-plural-2",
    }),
}
