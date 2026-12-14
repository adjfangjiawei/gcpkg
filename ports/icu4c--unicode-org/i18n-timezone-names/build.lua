local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-timezone-names",
        component = "i18n",
        lib_name = "icu_i18n_timezone_names",
        sources = { "i18n/timezone.cpp", "i18n/tzfmt.cpp", "i18n/tzgnames.cpp", "i18n/tznames.cpp", "i18n/tznames_impl.cpp" },
        cmake_package = "ICUI18nTimezoneNames",
        cmake_target = "ICU::i18n_timezone_names",
        pc_name = "icu-i18n-timezone-2",
        description = "Atomic ICU4C i18n unit i18n-timezone-names",
    }),
}
