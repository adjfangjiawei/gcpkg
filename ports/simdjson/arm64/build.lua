local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_arm64",
        unit_cpp = "arm64.cpp",
        with_generic_deps = true,
        is_isa_kernel = true,
        guard_macro = "SIMDJSON_IMPLEMENTATION_ARM64",
        cmake_package = "simdjsonArm64",
        cmake_target = "simdjson::arm64",
        description = "simdjson AArch64 NEON kernel atom",
    }),
}
