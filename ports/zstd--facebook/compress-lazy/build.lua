local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "compress-lazy",
        lib_name = "zstd_compress_lazy",
        cmake_package = "zstd_compress_lazy",
        cmake_target = "compress_lazy",
        pc_name = "libzstd-compress-lazy",
        pc_description = "Atomic zstd lazy and lazy2 matchfinders",
        sources = { "lib/compress/zstd_lazy.c" },
        extra_inc_subdirs = { "lib/compress" },
        deps = {
            { id = "ports/zstd--facebook/common",  lib = "zstd_common",  cmake_package = "zstd_common",  cmake_target = "zstd::common",  pc_name = "libzstd-common" },
            { id = "ports/zstd--facebook/entropy", lib = "zstd_entropy", cmake_package = "zstd_entropy", cmake_target = "zstd::entropy", pc_name = "libzstd-entropy" },
        },
    }),
}
