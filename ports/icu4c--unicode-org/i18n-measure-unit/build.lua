local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-measure-unit",
        component = "i18n",
        lib_name = "icu_i18n_measure_unit",
        sources = { "i18n/measfmt.cpp", "i18n/measunit.cpp", "i18n/measunit_extra.cpp", "i18n/measure.cpp", "i18n/quantityformatter.cpp" },
        cmake_package = "ICUI18nMeasureUnit",
        cmake_target = "ICU::i18n_measure_unit",
        pc_name = "icu-i18n-measure-1",
        description = "Atomic ICU4C i18n unit i18n-measure-unit",
    }),
}
