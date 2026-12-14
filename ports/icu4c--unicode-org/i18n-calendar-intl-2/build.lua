local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-calendar-intl-2",
        component = "i18n",
        lib_name = "icu_i18n_calendar_intl_2",
        sources = { "i18n/gregocal.cpp", "i18n/gregoimp.cpp", "i18n/hebrwcal.cpp", "i18n/indiancal.cpp", "i18n/islamcal.cpp" },
        cmake_package = "ICUI18nCalendarIntl2",
        cmake_target = "ICU::i18n_calendar_intl_2",
        pc_name = "icu-i18n-calendar-intl-2",
        description = "Atomic ICU4C i18n unit i18n-calendar-intl-2",
    }),
}
