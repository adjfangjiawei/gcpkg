local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "common",
        lib_name = "zstd_common",
        cmake_package = "zstd_common",
        cmake_target = "common",
        pc_name = "libzstd-common",
        pc_description = "Atomic zstd shared runtime utilities (links external xxhash/xxh64)",
        sources = {
            "lib/common/debug.c",
            "lib/common/error_private.c",
            "lib/common/pool.c",
            "lib/common/threading.c",
            "lib/common/zstd_common.c",
        },
        deps = {
            { id = "ports/xxhash--cyan4973/xxh64", lib = "xxh64", cmake_package = "xxh64", cmake_target = "xxHash::xxh64", pc_name = "libxxh64" },
        },
    }),
}
