local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-numrange-2",
        component = "i18n",
        lib_name = "icu_i18n_numrange_2",
        sources = { "i18n/numrange_fluent.cpp", "i18n/numrange_impl.cpp", "i18n/numsys.cpp", "i18n/scientificnumberformatter.cpp", "i18n/unum.cpp" },
        cmake_package = "ICUI18nNumrange2",
        cmake_target = "ICU::i18n_numrange_2",
        pc_name = "icu-i18n-numrange-2",
        description = "Atomic ICU4C i18n unit i18n-numrange-2",
    }),
}
