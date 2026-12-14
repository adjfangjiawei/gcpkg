local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "bcj-core",
        lib_name = "lzma_bcj_core",
        cmake_package = "xz_bcj_core",
        cmake_target = "bcj_core",
        pc_name = "liblzma-bcj-core",
        pc_description = "Atomic liblzma shared BCJ simple filter framework",
        sources = {
            "src/liblzma/simple/simple_coder.c",
            "src/liblzma/simple/simple_decoder.c",
            "src/liblzma/simple/simple_encoder.c",
        },
        defines = { "HAVE_ENCODERS", "HAVE_DECODERS" },
    }),
}
