local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "compress-mt",
        lib_name = "zstd_compress_mt",
        cmake_package = "zstd_compress_mt",
        cmake_target = "compress_mt",
        pc_name = "libzstd-compress-mt",
        pc_description = "Atomic zstd multithreaded frame compressor",
        sources = { "lib/compress/zstdmt_compress.c" },
        defines = { "ZSTD_MULTITHREAD" },
        extra_inc_subdirs = { "lib/compress" },
        deps = {
            { id = "ports/zstd--facebook/compress-core", lib = "zstd_compress_core", cmake_package = "zstd_compress_core", cmake_target = "zstd::compress_core", pc_name = "libzstd-compress-core" },
        },
    }),
}
