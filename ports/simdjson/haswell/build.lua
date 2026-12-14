local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_haswell",
        unit_cpp = "haswell.cpp",
        with_generic_deps = true,
        is_isa_kernel = true,
        guard_macro = "SIMDJSON_IMPLEMENTATION_HASWELL",
        cmake_package = "simdjsonHaswell",
        cmake_target = "simdjson::haswell",
        description = "simdjson x86_64 Haswell AVX2 kernel atom",
    }),
}
