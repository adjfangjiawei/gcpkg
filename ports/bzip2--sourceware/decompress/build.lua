local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "decompress",
        lib_name = "bz2_decompress",
        cmake_package = "bzip2_decompress",
        cmake_target = "decompress",
        pc_name = "bzip2-decompress",
        pc_description = "Atomic bzip2 BWT/Huffman decompressor",
        sources = { "decompress.c" },
        deps = {
            { id = "ports/bzip2--sourceware/tables",  lib = "bz2_tables",  cmake_package = "bzip2_tables",  cmake_target = "BZip2::tables",  pc_name = "bzip2-tables" },
            { id = "ports/bzip2--sourceware/huffman", lib = "bz2_huffman", cmake_package = "bzip2_huffman", cmake_target = "BZip2::huffman", pc_name = "bzip2-huffman" },
        },
    }),
}
