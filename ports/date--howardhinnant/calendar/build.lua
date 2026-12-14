local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_header_atom({
        port_id = "ports/date--howardhinnant/calendar",
        headers = { "date.h", "chrono_io.h" },
        consume_deps = {  },
        cmake_package = "DateCalendar",
        cmake_target = "date::calendar",
        pc_name = "date-calendar",
        description = "Atomic Howard Hinnant core civil calendar & chrono_io headers (date.h, chrono_io.h)",
    }),
}
