local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-calendar-base",
        component = "i18n",
        lib_name = "icu_i18n_calendar_base",
        sources = { "i18n/astro.cpp", "i18n/calendar.cpp", "i18n/cecal.cpp", "i18n/erarules.cpp", "i18n/ucal.cpp" },
        cmake_package = "ICUI18nCalendarBase",
        cmake_target = "ICU::i18n_calendar_base",
        pc_name = "icu-i18n-calendar-base",
        description = "Atomic ICU4C i18n unit i18n-calendar-base",
    }),
}
