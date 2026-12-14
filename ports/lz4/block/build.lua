local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "block",
        lib_name = "lz4_block",
        cmake_package = "lz4_block",
        cmake_target = "block",
        pc_name = "liblz4-block",
        pc_description = "Atomic LZ4 block compression/decompression algorithm",
        sources = { "lib/lz4.c" },
    }),
}
