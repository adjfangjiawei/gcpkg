local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "lzma2",
        lib_name = "lzma_lzma2",
        cmake_package = "xz_lzma2",
        cmake_target = "lzma2",
        pc_name = "liblzma-lzma2",
        pc_description = "Atomic liblzma LZMA2 encoder and decoder",
        sources = {
            "src/liblzma/lzma/lzma2_decoder.c",
            "src/liblzma/lzma/lzma2_encoder.c",
        },
        defines = { "HAVE_ENCODER_LZMA2", "HAVE_DECODER_LZMA2" },
        deps = {
            { id = "ports/xz--tukaani-project/lzma-dec", lib = "lzma_lzma_dec", cmake_package = "xz_lzma_dec", cmake_target = "LibLZMA::lzma_dec", pc_name = "liblzma-lzma-dec" },
            { id = "ports/xz--tukaani-project/lzma-enc", lib = "lzma_lzma_enc", cmake_package = "xz_lzma_enc", cmake_target = "LibLZMA::lzma_enc", pc_name = "liblzma-lzma-enc" },
        },
    }),
}
