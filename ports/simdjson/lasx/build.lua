local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_lasx",
        unit_cpp = "lasx.cpp",
        with_generic_deps = true,
        is_isa_kernel = true,
        guard_macro = "SIMDJSON_IMPLEMENTATION_LASX",
        cmake_package = "simdjsonLasx",
        cmake_target = "simdjson::lasx",
        description = "simdjson LoongArch64 LASX kernel atom",
    }),
}
