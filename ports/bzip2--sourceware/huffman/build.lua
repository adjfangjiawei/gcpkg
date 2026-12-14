local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "huffman",
        lib_name = "bz2_huffman",
        cmake_package = "bzip2_huffman",
        cmake_target = "huffman",
        pc_name = "bzip2-huffman",
        pc_description = "Atomic bzip2 Huffman coding table generator",
        sources = { "huffman.c" },
    }),
}
