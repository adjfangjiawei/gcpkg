local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-measure-converter",
        component = "i18n",
        lib_name = "icu_i18n_measure_converter",
        sources = { "i18n/tmunit.cpp", "i18n/tmutamt.cpp", "i18n/tmutfmt.cpp", "i18n/units_complexconverter.cpp", "i18n/units_converter.cpp" },
        cmake_package = "ICUI18nMeasureConverter",
        cmake_target = "ICU::i18n_measure_converter",
        pc_name = "icu-i18n-measure-2",
        description = "Atomic ICU4C i18n unit i18n-measure-converter",
    }),
}
