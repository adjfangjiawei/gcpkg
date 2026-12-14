local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "compress-fast",
        lib_name = "zstd_compress_fast",
        cmake_package = "zstd_compress_fast",
        cmake_target = "compress_fast",
        pc_name = "libzstd-compress-fast",
        pc_description = "Atomic zstd fast and double-fast matchfinders",
        sources = {
            "lib/compress/zstd_fast.c",
            "lib/compress/zstd_double_fast.c",
        },
        extra_inc_subdirs = { "lib/compress" },
        deps = {
            { id = "ports/zstd--facebook/common",  lib = "zstd_common",  cmake_package = "zstd_common",  cmake_target = "zstd::common",  pc_name = "libzstd-common" },
            { id = "ports/zstd--facebook/entropy", lib = "zstd_entropy", cmake_package = "zstd_entropy", cmake_target = "zstd::entropy", pc_name = "libzstd-entropy" },
        },
    }),
}
