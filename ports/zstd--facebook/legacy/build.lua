local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "legacy",
        lib_name = "zstd_legacy",
        cmake_package = "zstd_legacy",
        cmake_target = "legacy",
        pc_name = "libzstd-legacy",
        pc_description = "Atomic zstd legacy v0.5..v0.7 format decoders",
        sources = {
            "lib/legacy/zstd_v05.c",
            "lib/legacy/zstd_v06.c",
            "lib/legacy/zstd_v07.c",
        },
        defines = { "ZSTD_LEGACY_SUPPORT=5" },
        extra_inc_subdirs = { "lib/legacy" },
        deps = {
            { id = "ports/zstd--facebook/common",  lib = "zstd_common",  cmake_package = "zstd_common",  cmake_target = "zstd::common",  pc_name = "libzstd-common" },
            { id = "ports/zstd--facebook/entropy", lib = "zstd_entropy", cmake_package = "zstd_entropy", cmake_target = "zstd::entropy", pc_name = "libzstd-entropy" },
        },
    }),
}
