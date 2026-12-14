local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-regex-engine",
        component = "i18n",
        lib_name = "icu_i18n_regex_engine",
        sources = { "i18n/regexcmp.cpp", "i18n/regeximp.cpp", "i18n/regexst.cpp", "i18n/regextxt.cpp", "i18n/rematch.cpp" },
        cmake_package = "ICUI18nRegexEngine",
        cmake_target = "ICU::i18n_regex_engine",
        pc_name = "icu-i18n-regex-1",
        description = "Atomic ICU4C i18n unit i18n-regex-engine",
    }),
}
