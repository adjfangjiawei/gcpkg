local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_rvv_vls",
        unit_cpp = "rvv-vls.cpp",
        with_generic_deps = true,
        is_isa_kernel = true,
        guard_macro = "SIMDJSON_IMPLEMENTATION_RVV_VLS",
        cmake_package = "simdjsonRvvVls",
        cmake_target = "simdjson::rvv_vls",
        description = "simdjson RISC-V RVV-VLS kernel atom",
    }),
}
