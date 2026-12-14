local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-timezone-4",
        component = "i18n",
        lib_name = "icu_i18n_timezone_4",
        sources = { "i18n/wintzimpl.cpp", "i18n/zonemeta.cpp" },
        cmake_package = "ICUI18nTimezone4",
        cmake_target = "ICU::i18n_timezone_4",
        pc_name = "icu-i18n-timezone-4",
        description = "Atomic ICU4C i18n unit i18n-timezone-4",
    }),
}
