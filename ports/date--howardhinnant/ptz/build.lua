local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_header_atom({
        port_id = "ports/date--howardhinnant/ptz",
        headers = { "ptz.h" },
        consume_deps = { { id = "ports/date--howardhinnant/calendar", cmake_package = "DateCalendar", cmake_target = "date::calendar", pc_name = "date-calendar" }, { id = "ports/date--howardhinnant/tz", cmake_package = "DateTz", cmake_target = "date::date-tz", pc_name = "date-tz" } },
        cmake_package = "DatePtz",
        cmake_target = "date::ptz",
        pc_name = "date-ptz",
        description = "Atomic Howard Hinnant POSIX TZ string parser header (ptz.h)",
    }),
}
