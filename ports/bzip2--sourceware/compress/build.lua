local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "compress",
        lib_name = "bz2_compress",
        cmake_package = "bzip2_compress",
        cmake_target = "compress",
        pc_name = "bzip2-compress",
        pc_description = "Atomic bzip2 BWT/Huffman compressor",
        sources = { "blocksort.c", "compress.c" },
        deps = {
            { id = "ports/bzip2--sourceware/tables",  lib = "bz2_tables",  cmake_package = "bzip2_tables",  cmake_target = "BZip2::tables",  pc_name = "bzip2-tables" },
            { id = "ports/bzip2--sourceware/huffman", lib = "bz2_huffman", cmake_package = "bzip2_huffman", cmake_target = "BZip2::huffman", pc_name = "bzip2-huffman" },
        },
    }),
}
