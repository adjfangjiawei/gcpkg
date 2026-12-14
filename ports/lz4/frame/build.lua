local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "frame",
        lib_name = "lz4_frame",
        cmake_package = "lz4_frame",
        cmake_target = "frame",
        pc_name = "liblz4-frame",
        pc_description = "Atomic LZ4 Frame format codec (links external ports/xxhash--cyan4973/xxh32)",
        sources = { "lib/lz4frame.c" },
        patches = {
            ["lib/lz4frame.c"] = {
                {
                    desc = "replace vendored local xxhash.h include with owning port <xxhash.h>",
                    find = '#include "xxhash.h"',
                    replace = "#include <xxhash.h>",
                },
            },
        },
        deps = {
            { id = "ports/lz4/block", lib = "lz4_block", cmake_package = "lz4_block", cmake_target = "LZ4::block", pc_name = "liblz4-block" },
            { id = "ports/lz4/hc",    lib = "lz4_hc",    cmake_package = "lz4_hc",    cmake_target = "LZ4::hc",    pc_name = "liblz4-hc" },
            { id = "ports/xxhash--cyan4973/xxh32", lib = "xxh32", cmake_package = "xxh32", cmake_target = "xxHash::xxh32", pc_name = "libxxh32" },
        },
    }),
}
