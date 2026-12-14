local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-calendar-intl-3",
        component = "i18n",
        lib_name = "icu_i18n_calendar_intl_3",
        sources = { "i18n/iso8601cal.cpp", "i18n/japancal.cpp", "i18n/persncal.cpp", "i18n/taiwncal.cpp" },
        cmake_package = "ICUI18nCalendarIntl3",
        cmake_target = "ICU::i18n_calendar_intl_3",
        pc_name = "icu-i18n-calendar-intl-3",
        description = "Atomic ICU4C i18n unit i18n-calendar-intl-3",
    }),
}
