local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "decompress",
        lib_name = "zstd_decompress",
        cmake_package = "zstd_decompress",
        cmake_target = "decompress",
        pc_name = "libzstd-decompress",
        pc_description = "Atomic zstd frame, block, and dictionary decompressor",
        sources = {
            "lib/decompress/zstd_ddict.c",
            "lib/decompress/zstd_decompress.c",
            "lib/decompress/zstd_decompress_block.c",
        },
        legacy_define = true,
        extra_inc_subdirs = { "lib/decompress", "lib/legacy" },
        deps = {
            { id = "ports/zstd--facebook/common",  lib = "zstd_common",  cmake_package = "zstd_common",  cmake_target = "zstd::common",  pc_name = "libzstd-common" },
            { id = "ports/zstd--facebook/entropy", lib = "zstd_entropy", cmake_package = "zstd_entropy", cmake_target = "zstd::entropy", pc_name = "libzstd-entropy" },
            { id = "ports/zstd--facebook/legacy",  lib = "zstd_legacy",  cmake_package = "zstd_legacy",  cmake_target = "zstd::legacy",  pc_name = "libzstd-legacy", optional = true },
        },
    }),
}
