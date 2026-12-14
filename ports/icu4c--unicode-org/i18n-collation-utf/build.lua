local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-collation-utf",
        component = "i18n",
        lib_name = "icu_i18n_collation_utf",
        sources = { "i18n/utf16collationiterator.cpp", "i18n/utf8collationiterator.cpp" },
        cmake_package = "ICUI18nCollationUtf",
        cmake_target = "ICU::i18n_collation_utf",
        pc_name = "icu-i18n-collation-7",
        description = "Atomic ICU4C i18n unit i18n-collation-utf",
    }),
}
