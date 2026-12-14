local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-currency",
        component = "i18n",
        lib_name = "icu_i18n_currency",
        sources = { "i18n/curramt.cpp", "i18n/currfmt.cpp", "i18n/currpinf.cpp", "i18n/currunit.cpp" },
        cmake_package = "ICUI18nCurrency",
        cmake_target = "ICU::i18n_currency",
        pc_name = "icu-i18n-currency",
        description = "Atomic ICU4C i18n unit i18n-currency",
    }),
}
