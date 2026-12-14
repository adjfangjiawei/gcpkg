local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_ppc64",
        unit_cpp = "ppc64.cpp",
        with_generic_deps = true,
        is_isa_kernel = true,
        guard_macro = "SIMDJSON_IMPLEMENTATION_PPC64",
        cmake_package = "simdjsonPpc64",
        cmake_target = "simdjson::ppc64",
        description = "simdjson PowerPC64 Altivec kernel atom",
    }),
}
