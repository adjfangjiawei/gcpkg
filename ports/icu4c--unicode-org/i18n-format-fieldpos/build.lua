local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-format-fieldpos",
        component = "i18n",
        lib_name = "icu_i18n_format_fieldpos",
        sources = { "i18n/string_segment.cpp", "i18n/ufieldpositer.cpp" },
        cmake_package = "ICUI18nFormatFieldpos",
        cmake_target = "ICU::i18n_format_fieldpos",
        pc_name = "icu-i18n-format-base-3",
        description = "Atomic ICU4C i18n unit i18n-format-fieldpos",
    }),
}
