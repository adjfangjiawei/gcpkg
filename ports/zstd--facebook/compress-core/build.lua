local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "compress-core",
        lib_name = "zstd_compress_core",
        cmake_package = "zstd_compress_core",
        cmake_target = "compress_core",
        pc_name = "libzstd-compress-core",
        pc_description = "Atomic zstd block and frame compressor core",
        sources = {
            "lib/compress/zstd_compress.c",
            "lib/compress/zstd_compress_literals.c",
            "lib/compress/zstd_compress_sequences.c",
            "lib/compress/zstd_compress_superblock.c",
            "lib/compress/zstd_preSplit.c",
        },
        extra_inc_subdirs = { "lib/compress" },
        deps = {
            { id = "ports/zstd--facebook/common",        lib = "zstd_common",        cmake_package = "zstd_common",        cmake_target = "zstd::common",        pc_name = "libzstd-common" },
            { id = "ports/zstd--facebook/entropy",       lib = "zstd_entropy",       cmake_package = "zstd_entropy",       cmake_target = "zstd::entropy",       pc_name = "libzstd-entropy" },
            { id = "ports/zstd--facebook/compress-fast", lib = "zstd_compress_fast", cmake_package = "zstd_compress_fast", cmake_target = "zstd::compress_fast", pc_name = "libzstd-compress-fast" },
            { id = "ports/zstd--facebook/compress-lazy", lib = "zstd_compress_lazy", cmake_package = "zstd_compress_lazy", cmake_target = "zstd::compress_lazy", pc_name = "libzstd-compress-lazy" },
            { id = "ports/zstd--facebook/compress-opt",  lib = "zstd_compress_opt",  cmake_package = "zstd_compress_opt",  cmake_target = "zstd::compress_opt",  pc_name = "libzstd-compress-opt" },
        },
    }),
}
