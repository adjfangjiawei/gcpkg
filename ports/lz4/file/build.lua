local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "file",
        lib_name = "lz4_file",
        cmake_package = "lz4_file",
        cmake_target = "file",
        pc_name = "liblz4-file",
        pc_description = "Atomic LZ4 stdio file wrapper",
        sources = { "lib/lz4file.c" },
        deps = {
            { id = "ports/lz4/frame", lib = "lz4_frame", cmake_package = "lz4_frame", cmake_target = "LZ4::frame", pc_name = "liblz4-frame" },
        },
    }),
}
