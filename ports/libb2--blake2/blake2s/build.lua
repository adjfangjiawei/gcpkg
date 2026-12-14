local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_algorithm_atom({
        name = "blake2s",
        lib_name = "blake2s",
        cmake_package = "blake2s",
        cmake_target = "blake2s",
        pc_name = "libblake2s",
        pc_description = "Atomic BLAKE2s cryptographic hash algorithm",
        sources = { "src/blake2s-ref.c" },
    }),
}
