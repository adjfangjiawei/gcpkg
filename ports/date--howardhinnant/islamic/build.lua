local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_header_atom({
        port_id = "ports/date--howardhinnant/islamic",
        headers = { "islamic.h" },
        consume_deps = { { id = "ports/date--howardhinnant/calendar", cmake_package = "DateCalendar", cmake_target = "date::calendar", pc_name = "date-calendar" } },
        cmake_package = "DateIslamic",
        cmake_target = "date::islamic",
        pc_name = "date-islamic",
        description = "Atomic Howard Hinnant Islamic Hijri calendar header (islamic.h)",
    }),
}
