local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "bzlib",
        lib_name = "bz2_bzlib",
        cmake_package = "bzip2_bzlib",
        cmake_target = "bzlib",
        pc_name = "bzip2-bzlib",
        pc_description = "Atomic bzip2 high-level BZ2 stream API",
        sources = { "bzlib.c" },
        deps = {
            { id = "ports/bzip2--sourceware/tables",     lib = "bz2_tables",     cmake_package = "bzip2_tables",     cmake_target = "BZip2::tables",     pc_name = "bzip2-tables" },
            { id = "ports/bzip2--sourceware/huffman",    lib = "bz2_huffman",    cmake_package = "bzip2_huffman",    cmake_target = "BZip2::huffman",    pc_name = "bzip2-huffman" },
            { id = "ports/bzip2--sourceware/compress",   lib = "bz2_compress",   cmake_package = "bzip2_compress",   cmake_target = "BZip2::compress",   pc_name = "bzip2-compress" },
            { id = "ports/bzip2--sourceware/decompress", lib = "bz2_decompress", cmake_package = "bzip2_decompress", cmake_target = "BZip2::decompress", pc_name = "bzip2-decompress" },
        },
    }),
}
