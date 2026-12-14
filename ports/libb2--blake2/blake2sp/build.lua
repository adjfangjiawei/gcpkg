local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_algorithm_atom({
        name = "blake2sp",
        lib_name = "blake2sp",
        cmake_package = "blake2sp",
        cmake_target = "blake2sp",
        pc_name = "libblake2sp",
        pc_description = "Atomic BLAKE2sp tree-hash algorithm",
        sources = { "src/blake2sp.c" },
        atom_deps = {
            {
                id = "ports/libb2--blake2/blake2s",
                lib = "blake2s",
                cmake_package = "blake2s",
                cmake_target = "libb2::blake2s",
                pc_name = "libblake2s",
            },
        },
    }),
}
