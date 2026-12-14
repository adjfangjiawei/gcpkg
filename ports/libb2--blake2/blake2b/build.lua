local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_algorithm_atom({
        name = "blake2b",
        lib_name = "blake2b",
        cmake_package = "blake2b",
        cmake_target = "blake2b",
        pc_name = "libblake2b",
        pc_description = "Atomic BLAKE2b cryptographic hash algorithm",
        sources = { "src/blake2b-ref.c" },
    }),
}
