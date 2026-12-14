local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-format-base-3",
        component = "i18n",
        lib_name = "icu_i18n_format_base_3",
        sources = { "i18n/string_segment.cpp", "i18n/ufieldpositer.cpp" },
        cmake_package = "ICUI18nFormatBase3",
        cmake_target = "ICU::i18n_format_base_3",
        pc_name = "icu-i18n-format-base-3",
        description = "Atomic ICU4C i18n unit i18n-format-base-3",
    }),
}
