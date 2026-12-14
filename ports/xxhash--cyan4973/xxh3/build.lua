local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_algorithm_atom({
        name = "xxh3",
        lib_name = "xxh3",
        cmake_package = "xxh3",
        cmake_target = "xxh3",
        pc_name = "libxxh3",
        pc_description = "Atomic XXH3 / XXH128 hash algorithm",
        use_patched_xxhash = true,
        defines = { "XXH_NO_XXH32", "XXH_NO_XXH64" },
    }),
}
