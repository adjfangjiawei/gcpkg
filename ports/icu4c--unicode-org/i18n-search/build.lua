local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-search",
        component = "i18n",
        lib_name = "icu_i18n_search",
        sources = { "i18n/search.cpp", "i18n/stsearch.cpp", "i18n/usearch.cpp" },
        cmake_package = "ICUI18nSearch",
        cmake_target = "ICU::i18n_search",
        pc_name = "icu-i18n-search",
        description = "Atomic ICU4C i18n unit i18n-search",
    }),
}
