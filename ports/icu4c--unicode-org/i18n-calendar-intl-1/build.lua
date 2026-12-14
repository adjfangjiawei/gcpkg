local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-calendar-intl-1",
        component = "i18n",
        lib_name = "icu_i18n_calendar_intl_1",
        sources = { "i18n/buddhcal.cpp", "i18n/chnsecal.cpp", "i18n/coptccal.cpp", "i18n/dangical.cpp", "i18n/ethpccal.cpp" },
        cmake_package = "ICUI18nCalendarIntl1",
        cmake_target = "ICU::i18n_calendar_intl_1",
        pc_name = "icu-i18n-calendar-intl-1",
        description = "Atomic ICU4C i18n unit i18n-calendar-intl-1",
    }),
}
