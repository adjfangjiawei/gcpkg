local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "dictbuilder",
        lib_name = "zstd_dictbuilder",
        cmake_package = "zstd_dictbuilder",
        cmake_target = "dictbuilder",
        pc_name = "libzstd-dictbuilder",
        pc_description = "Atomic zstd dictionary builder (cover/fastcover/divsufsort)",
        sources = {
            "lib/dictBuilder/cover.c",
            "lib/dictBuilder/divsufsort.c",
            "lib/dictBuilder/fastcover.c",
            "lib/dictBuilder/zdict.c",
        },
        extra_inc_subdirs = { "lib/dictBuilder", "lib/compress" },
        deps = {
            { id = "ports/zstd--facebook/common",        lib = "zstd_common",        cmake_package = "zstd_common",        cmake_target = "zstd::common",        pc_name = "libzstd-common" },
            { id = "ports/zstd--facebook/entropy",       lib = "zstd_entropy",       cmake_package = "zstd_entropy",       cmake_target = "zstd::entropy",       pc_name = "libzstd-entropy" },
            { id = "ports/zstd--facebook/compress-core", lib = "zstd_compress_core", cmake_package = "zstd_compress_core", cmake_target = "zstd::compress_core", pc_name = "libzstd-compress-core" },
        },
    }),
}
