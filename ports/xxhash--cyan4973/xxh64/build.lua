local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_algorithm_atom({
        name = "xxh64",
        lib_name = "xxh64",
        cmake_package = "xxh64",
        cmake_target = "xxh64",
        pc_name = "libxxh64",
        pc_description = "Atomic XXH64 64-bit hash algorithm",
        use_patched_xxhash = true,
        defines = { "XXH_NO_XXH32", "XXH_NO_XXH3" },
    }),
}
