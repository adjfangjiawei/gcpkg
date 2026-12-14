local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_algorithm_atom({
        name = "xxh32",
        lib_name = "xxh32",
        cmake_package = "xxh32",
        cmake_target = "xxh32",
        pc_name = "libxxh32",
        pc_description = "Atomic XXH32 32-bit hash algorithm",
        use_patched_xxhash = true,
        defines = { "XXH_NO_LONG_LONG", "XXH_NO_XXH3" },
    }),
}
