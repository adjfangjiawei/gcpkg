local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_icelake",
        unit_cpp = "icelake.cpp",
        with_generic_deps = true,
        is_isa_kernel = true,
        guard_macro = "SIMDJSON_IMPLEMENTATION_ICELAKE",
        cmake_package = "simdjsonIcelake",
        cmake_target = "simdjson::icelake",
        description = "simdjson x86_64 Icelake AVX-512 kernel atom",
    }),
}
