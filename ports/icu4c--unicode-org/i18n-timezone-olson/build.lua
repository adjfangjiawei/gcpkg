local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-timezone-olson",
        component = "i18n",
        lib_name = "icu_i18n_timezone_olson",
        sources = { "i18n/basictz.cpp", "i18n/dtrule.cpp", "i18n/olsontz.cpp", "i18n/rbtz.cpp", "i18n/simpletz.cpp" },
        cmake_package = "ICUI18nTimezoneOlson",
        cmake_target = "ICU::i18n_timezone_olson",
        pc_name = "icu-i18n-timezone-1",
        description = "Atomic ICU4C i18n unit i18n-timezone-olson",
    }),
}
