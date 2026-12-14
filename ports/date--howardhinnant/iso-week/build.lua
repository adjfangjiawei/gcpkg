local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_header_atom({
        port_id = "ports/date--howardhinnant/iso-week",
        headers = { "iso_week.h" },
        consume_deps = { { id = "ports/date--howardhinnant/calendar", cmake_package = "DateCalendar", cmake_target = "date::calendar", pc_name = "date-calendar" } },
        cmake_package = "DateIsoWeek",
        cmake_target = "date::iso_week",
        pc_name = "date-iso-week",
        description = "Atomic Howard Hinnant ISO 8601 week calendar header (iso_week.h)",
    }),
}
