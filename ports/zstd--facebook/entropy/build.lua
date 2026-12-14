local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "entropy",
        lib_name = "zstd_entropy",
        cmake_package = "zstd_entropy",
        cmake_target = "entropy",
        pc_name = "libzstd-entropy",
        pc_description = "Atomic zstd FSE and Huffman entropy codecs",
        sources = {
            "lib/common/entropy_common.c",
            "lib/common/fse_decompress.c",
            "lib/compress/hist.c",
            "lib/compress/fse_compress.c",
            "lib/compress/huf_compress.c",
            "lib/decompress/huf_decompress.c",
        },
        asm_x86_64 = { "lib/decompress/huf_decompress_amd64.S" },
        extra_inc_subdirs = { "lib/compress", "lib/decompress" },
        deps = {
            { id = "ports/zstd--facebook/common", lib = "zstd_common", cmake_package = "zstd_common", cmake_target = "zstd::common", pc_name = "libzstd-common" },
        },
    }),
}
