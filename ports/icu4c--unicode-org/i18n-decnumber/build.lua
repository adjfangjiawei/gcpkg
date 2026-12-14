local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-decnumber",
        component = "i18n",
        lib_name = "icu_i18n_decnumber",
        sources = { "i18n/decContext.cpp", "i18n/decNumber.cpp" },
        cmake_package = "ICUI18nDecnumber",
        cmake_target = "ICU::i18n_decnumber",
        pc_name = "icu-i18n-decnumber",
        description = "Atomic ICU4C i18n unit i18n-decnumber",
    }),
}
