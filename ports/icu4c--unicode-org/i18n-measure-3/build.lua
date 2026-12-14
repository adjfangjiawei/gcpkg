local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-measure-3",
        component = "i18n",
        lib_name = "icu_i18n_measure_3",
        sources = { "i18n/units_data.cpp", "i18n/units_router.cpp" },
        cmake_package = "ICUI18nMeasure3",
        cmake_target = "ICU::i18n_measure_3",
        pc_name = "icu-i18n-measure-3",
        description = "Atomic ICU4C i18n unit i18n-measure-3",
    }),
}
