local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-collation-capi",
        component = "i18n",
        lib_name = "icu_i18n_collation_capi",
        sources = { "i18n/ucol.cpp", "i18n/ucol_res.cpp", "i18n/ucol_sit.cpp", "i18n/ucoleitr.cpp", "i18n/uitercollationiterator.cpp" },
        cmake_package = "ICUI18nCollationCapi",
        cmake_target = "ICU::i18n_collation_capi",
        pc_name = "icu-i18n-collation-6",
        description = "Atomic ICU4C i18n unit i18n-collation-capi",
    }),
}
