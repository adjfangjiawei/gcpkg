local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-rbnf",
        component = "i18n",
        lib_name = "icu_i18n_rbnf",
        sources = { "i18n/nfrs.cpp", "i18n/nfrule.cpp", "i18n/nfsubs.cpp", "i18n/rbnf.cpp" },
        cmake_package = "ICUI18nRbnf",
        cmake_target = "ICU::i18n_rbnf",
        pc_name = "icu-i18n-rbnf",
        description = "Atomic ICU4C i18n unit i18n-rbnf",
    }),
}
