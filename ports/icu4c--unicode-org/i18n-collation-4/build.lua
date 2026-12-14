local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-collation-4",
        component = "i18n",
        lib_name = "icu_i18n_collation_4",
        sources = { "i18n/collationkeys.cpp", "i18n/collationroot.cpp", "i18n/collationrootelements.cpp", "i18n/collationruleparser.cpp", "i18n/collationsets.cpp" },
        cmake_package = "ICUI18nCollation4",
        cmake_target = "ICU::i18n_collation_4",
        pc_name = "icu-i18n-collation-4",
        description = "Atomic ICU4C i18n unit i18n-collation-4",
    }),
}
