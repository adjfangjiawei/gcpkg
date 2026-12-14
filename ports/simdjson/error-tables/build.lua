local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_error_tables",
        unit_cpp = "internal/error_tables.cpp",
        cmake_package = "simdjsonErrorTables",
        cmake_target = "simdjson::error_tables",
        description = "simdjson error message tables atom",
    }),
}
