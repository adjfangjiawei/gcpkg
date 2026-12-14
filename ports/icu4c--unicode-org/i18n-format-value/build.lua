local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-format-value",
        component = "i18n",
        lib_name = "icu_i18n_format_value",
        sources = { "i18n/formattedval_iterimpl.cpp", "i18n/formattedval_sbimpl.cpp", "i18n/formattedvalue.cpp", "i18n/fphdlimp.cpp", "i18n/fpositer.cpp" },
        cmake_package = "ICUI18nFormatValue",
        cmake_target = "ICU::i18n_format_value",
        pc_name = "icu-i18n-format-base-2",
        description = "Atomic ICU4C i18n unit i18n-format-value",
    }),
}
