local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-region",
        component = "i18n",
        lib_name = "icu_i18n_region",
        sources = { "i18n/region.cpp", "i18n/sharedbreakiterator.cpp", "i18n/ucln_in.cpp", "i18n/ulocdata.cpp", "i18n/uregion.cpp" },
        cmake_package = "ICUI18nRegion",
        cmake_target = "ICU::i18n_region",
        pc_name = "icu-i18n-region",
        description = "Atomic ICU4C i18n unit i18n-region",
    }),
}
