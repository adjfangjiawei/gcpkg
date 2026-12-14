local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "lzma-dec",
        lib_name = "lzma_lzma_dec",
        cmake_package = "xz_lzma_dec",
        cmake_target = "lzma_dec",
        pc_name = "liblzma-lzma-dec",
        pc_description = "Atomic liblzma LZMA1 decoder",
        sources = { "src/liblzma/lzma/lzma_decoder.c" },
        defines = { "HAVE_DECODER_LZMA1", "HAVE_DECODER_LZMA2" },
        deps = {
            { id = "ports/xz--tukaani-project/lz", lib = "lzma_lz", cmake_package = "xz_lz", cmake_target = "LibLZMA::lz", pc_name = "liblzma-lz" },
        },
    }),
}
