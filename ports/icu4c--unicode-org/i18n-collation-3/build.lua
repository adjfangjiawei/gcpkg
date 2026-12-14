local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-collation-3",
        component = "i18n",
        lib_name = "icu_i18n_collation_3",
        sources = { "i18n/collationdatawriter.cpp", "i18n/collationfastlatin.cpp", "i18n/collationfastlatinbuilder.cpp", "i18n/collationfcd.cpp", "i18n/collationiterator.cpp" },
        cmake_package = "ICUI18nCollation3",
        cmake_target = "ICU::i18n_collation_3",
        pc_name = "icu-i18n-collation-3",
        description = "Atomic ICU4C i18n unit i18n-collation-3",
    }),
}
