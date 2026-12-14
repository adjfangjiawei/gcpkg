local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_lsx",
        unit_cpp = "lsx.cpp",
        with_generic_deps = true,
        is_isa_kernel = true,
        guard_macro = "SIMDJSON_IMPLEMENTATION_LSX",
        cmake_package = "simdjsonLsx",
        cmake_target = "simdjson::lsx",
        description = "simdjson LoongArch64 LSX kernel atom",
    }),
}
