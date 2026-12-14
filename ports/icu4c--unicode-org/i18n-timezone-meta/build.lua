local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-timezone-meta",
        component = "i18n",
        lib_name = "icu_i18n_timezone_meta",
        sources = { "i18n/wintzimpl.cpp", "i18n/zonemeta.cpp" },
        cmake_package = "ICUI18nTimezoneMeta",
        cmake_target = "ICU::i18n_timezone_meta",
        pc_name = "icu-i18n-timezone-4",
        description = "Atomic ICU4C i18n unit i18n-timezone-meta",
    }),
}
