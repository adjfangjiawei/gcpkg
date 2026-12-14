local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_algorithm_atom({
        name = "x86dispatch",
        lib_name = "xxh_x86dispatch",
        cmake_package = "xxh_x86dispatch",
        cmake_target = "x86dispatch",
        pc_name = "libxxh_x86dispatch",
        pc_description = "Atomic xxHash x86/x86_64 SIMD runtime dispatcher",
        use_patched_xxhash = false,
        sources = { "xxh_x86dispatch.c" },
        defines = { "XXH_X86DISPATCH_ALLOW_AVX" },
    }),
}
