local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_fallback",
        unit_cpp = "fallback.cpp",
        with_generic_deps = true,
        is_isa_kernel = true,
        guard_macro = "SIMDJSON_IMPLEMENTATION_FALLBACK",
        cmake_package = "simdjsonFallback",
        cmake_target = "simdjson::fallback",
        description = "simdjson portable scalar fallback kernel atom",
    }),
}
