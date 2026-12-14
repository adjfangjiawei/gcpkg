local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_algorithm_atom({
        name = "blake2bp",
        lib_name = "blake2bp",
        cmake_package = "blake2bp",
        cmake_target = "blake2bp",
        pc_name = "libblake2bp",
        pc_description = "Atomic BLAKE2bp tree-hash algorithm",
        sources = { "src/blake2bp.c" },
        atom_deps = {
            {
                id = "ports/libb2--blake2/blake2b",
                lib = "blake2b",
                cmake_package = "blake2b",
                cmake_target = "libb2::blake2b",
                pc_name = "libblake2b",
            },
        },
    }),
}
