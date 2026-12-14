local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "lzma-enc",
        lib_name = "lzma_lzma_enc",
        cmake_package = "xz_lzma_enc",
        cmake_target = "lzma_enc",
        pc_name = "liblzma-lzma-enc",
        pc_description = "Atomic liblzma LZMA1 encoder",
        sources = {
            "src/liblzma/lzma/fastpos_table.c",
            "src/liblzma/lzma/lzma_encoder.c",
            "src/liblzma/lzma/lzma_encoder_optimum_fast.c",
            "src/liblzma/lzma/lzma_encoder_optimum_normal.c",
            "src/liblzma/lzma/lzma_encoder_presets.c",
        },
        defines = {
            "HAVE_ENCODER_LZMA1", "HAVE_ENCODER_LZMA2",
            "HAVE_MF_HC3", "HAVE_MF_HC4", "HAVE_MF_BT2", "HAVE_MF_BT3", "HAVE_MF_BT4",
        },
        deps = {
            { id = "ports/xz--tukaani-project/rangecoder", lib = "lzma_rangecoder", cmake_package = "xz_rangecoder", cmake_target = "LibLZMA::rangecoder", pc_name = "liblzma-rangecoder" },
            { id = "ports/xz--tukaani-project/lz",         lib = "lzma_lz",         cmake_package = "xz_lz",         cmake_target = "LibLZMA::lz",         pc_name = "liblzma-lz" },
        },
    }),
}
