local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "hc",
        lib_name = "lz4_hc",
        cmake_package = "lz4_hc",
        cmake_target = "hc",
        pc_name = "liblz4-hc",
        pc_description = "Atomic LZ4 High-Compression (HC) codec",
        sources = { "lib/lz4hc.c" },
        deps = {
            { id = "ports/lz4/block", lib = "lz4_block", cmake_package = "lz4_block", cmake_target = "LZ4::block", pc_name = "liblz4-block" },
        },
    }),
}
