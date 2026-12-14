local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-collation-data",
        component = "i18n",
        lib_name = "icu_i18n_collation_data",
        sources = { "i18n/collationbuilder.cpp", "i18n/collationcompare.cpp", "i18n/collationdata.cpp", "i18n/collationdatabuilder.cpp", "i18n/collationdatareader.cpp" },
        cmake_package = "ICUI18nCollationData",
        cmake_target = "ICU::i18n_collation_data",
        pc_name = "icu-i18n-collation-2",
        description = "Atomic ICU4C i18n unit i18n-collation-data",
    }),
}
