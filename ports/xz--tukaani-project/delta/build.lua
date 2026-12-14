local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "delta",
        lib_name = "lzma_delta",
        cmake_package = "xz_delta",
        cmake_target = "delta",
        pc_name = "liblzma-delta",
        pc_description = "Atomic liblzma Delta filter",
        sources = {
            "src/liblzma/delta/delta_common.c",
            "src/liblzma/delta/delta_decoder.c",
            "src/liblzma/delta/delta_encoder.c",
        },
        defines = { "HAVE_ENCODER_DELTA", "HAVE_DECODER_DELTA" },
    }),
}
