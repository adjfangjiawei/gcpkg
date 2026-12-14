local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-regex-capi",
        component = "i18n",
        lib_name = "icu_i18n_regex_capi",
        sources = { "i18n/uregex.cpp", "i18n/uregexc.cpp" },
        cmake_package = "ICUI18nRegexCapi",
        cmake_target = "ICU::i18n_regex_capi",
        pc_name = "icu-i18n-regex-2",
        description = "Atomic ICU4C i18n unit i18n-regex-capi",
    }),
}
