local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-format-formattable",
        component = "i18n",
        lib_name = "icu_i18n_format_formattable",
        sources = { "i18n/displayoptions.cpp", "i18n/fmtable.cpp", "i18n/fmtable_cnv.cpp", "i18n/format.cpp", "i18n/formatted_string_builder.cpp" },
        cmake_package = "ICUI18nFormatFormattable",
        cmake_target = "ICU::i18n_format_formattable",
        pc_name = "icu-i18n-format-base-1",
        description = "Atomic ICU4C i18n unit i18n-format-formattable",
    }),
}
