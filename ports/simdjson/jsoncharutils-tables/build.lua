local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_jsoncharutils_tables",
        unit_cpp = "internal/jsoncharutils_tables.cpp",
        cmake_package = "simdjsonJsoncharutilsTables",
        cmake_target = "simdjson::jsoncharutils_tables",
        description = "simdjson JSON character lookup tables atom",
    }),
}
