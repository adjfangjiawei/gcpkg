local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-plural-1",
        component = "i18n",
        lib_name = "icu_i18n_plural_1",
        sources = { "i18n/choicfmt.cpp", "i18n/gender.cpp", "i18n/pluralranges.cpp", "i18n/plurfmt.cpp", "i18n/plurrule.cpp" },
        cmake_package = "ICUI18nPlural1",
        cmake_target = "ICU::i18n_plural_1",
        pc_name = "icu-i18n-plural-1",
        description = "Atomic ICU4C i18n unit i18n-plural-1",
    }),
}
