local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_numberparsing_tables",
        unit_cpp = "internal/numberparsing_tables.cpp",
        cmake_package = "simdjsonNumberparsingTables",
        cmake_target = "simdjson::numberparsing_tables",
        description = "simdjson number parsing power-of-5 tables atom",
    }),
}
