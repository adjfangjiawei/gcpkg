local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-collation-1",
        component = "i18n",
        lib_name = "icu_i18n_collation_1",
        sources = { "i18n/alphaindex.cpp", "i18n/bocsu.cpp", "i18n/coleitr.cpp", "i18n/coll.cpp", "i18n/collation.cpp" },
        cmake_package = "ICUI18nCollation1",
        cmake_target = "ICU::i18n_collation_1",
        pc_name = "icu-i18n-collation-1",
        description = "Atomic ICU4C i18n unit i18n-collation-1",
    }),
}
