local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_header_atom({
        port_id = "ports/date--howardhinnant/julian",
        headers = { "julian.h" },
        consume_deps = { { id = "ports/date--howardhinnant/calendar", cmake_package = "DateCalendar", cmake_target = "date::calendar", pc_name = "date-calendar" } },
        cmake_package = "DateJulian",
        cmake_target = "date::julian",
        pc_name = "date-julian",
        description = "Atomic Howard Hinnant Julian calendar header (julian.h)",
    }),
}
