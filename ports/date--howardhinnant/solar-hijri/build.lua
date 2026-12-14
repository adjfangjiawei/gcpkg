local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_header_atom({
        port_id = "ports/date--howardhinnant/solar-hijri",
        headers = { "solar_hijri.h" },
        consume_deps = { { id = "ports/date--howardhinnant/calendar", cmake_package = "DateCalendar", cmake_target = "date::calendar", pc_name = "date-calendar" } },
        cmake_package = "DateSolarHijri",
        cmake_target = "date::solar_hijri",
        pc_name = "date-solar-hijri",
        description = "Atomic Howard Hinnant Solar Hijri (Persian) calendar header (solar_hijri.h)",
    }),
}
