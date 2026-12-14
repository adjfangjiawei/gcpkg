local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-collation-tailoring",
        component = "i18n",
        lib_name = "icu_i18n_collation_tailoring",
        sources = { "i18n/collationsettings.cpp", "i18n/collationtailoring.cpp", "i18n/collationweights.cpp", "i18n/rulebasedcollator.cpp", "i18n/sortkey.cpp" },
        cmake_package = "ICUI18nCollationTailoring",
        cmake_target = "ICU::i18n_collation_tailoring",
        pc_name = "icu-i18n-collation-5",
        description = "Atomic ICU4C i18n unit i18n-collation-tailoring",
    }),
}
