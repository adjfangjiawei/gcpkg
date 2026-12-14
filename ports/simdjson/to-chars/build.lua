local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_to_chars",
        unit_cpp = "to_chars.cpp",
        cmake_package = "simdjsonToChars",
        cmake_target = "simdjson::to_chars",
        description = "simdjson fast to_chars atom",
    }),
}
