local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "compress-opt",
        lib_name = "zstd_compress_opt",
        cmake_package = "zstd_compress_opt",
        cmake_target = "compress_opt",
        pc_name = "libzstd-compress-opt",
        pc_description = "Atomic zstd optimal parser and long-distance matcher (LDM)",
        sources = {
            "lib/compress/zstd_opt.c",
            "lib/compress/zstd_ldm.c",
        },
        extra_inc_subdirs = { "lib/compress" },
        deps = {
            { id = "ports/zstd--facebook/common",  lib = "zstd_common",  cmake_package = "zstd_common",  cmake_target = "zstd::common",  pc_name = "libzstd-common" },
            { id = "ports/zstd--facebook/entropy", lib = "zstd_entropy", cmake_package = "zstd_entropy", cmake_target = "zstd::entropy", pc_name = "libzstd-entropy" },
        },
    }),
}
