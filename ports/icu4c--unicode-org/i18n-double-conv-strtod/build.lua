local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-double-conv-strtod",
        component = "i18n",
        lib_name = "icu_i18n_double_conv_strtod",
        sources = { "i18n/double-conversion-string-to-double.cpp", "i18n/double-conversion-strtod.cpp" },
        cmake_package = "ICUI18nDoubleConvStrtod",
        cmake_target = "ICU::i18n_double_conv_strtod",
        pc_name = "icu-i18n-double-conv-2",
        description = "Atomic ICU4C i18n unit i18n-double-conv-strtod",
    }),
}
