local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_from_chars",
        unit_cpp = "from_chars.cpp",
        cmake_package = "simdjsonFromChars",
        cmake_target = "simdjson::from_chars",
        description = "simdjson fast from_chars atom",
    }),
}
