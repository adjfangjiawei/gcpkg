local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_westmere",
        unit_cpp = "westmere.cpp",
        with_generic_deps = true,
        is_isa_kernel = true,
        guard_macro = "SIMDJSON_IMPLEMENTATION_WESTMERE",
        cmake_package = "simdjsonWestmere",
        cmake_target = "simdjson::westmere",
        description = "simdjson x86_64 Westmere SSE4.2 kernel atom",
    }),
}
