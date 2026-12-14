local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "lz",
        lib_name = "lzma_lz",
        cmake_package = "xz_lz",
        cmake_target = "lz",
        pc_name = "liblzma-lz",
        pc_description = "Atomic liblzma LZ77 sliding window and matchfinders",
        sources = {
            "src/liblzma/lz/lz_decoder.c",
            "src/liblzma/lz/lz_encoder.c",
            "src/liblzma/lz/lz_encoder_mf.c",
        },
        defines = { "HAVE_MF_HC3", "HAVE_MF_HC4", "HAVE_MF_BT2", "HAVE_MF_BT3", "HAVE_MF_BT4" },
        deps = {
            { id = "ports/xz--tukaani-project/check-crc32", lib = "lzma_check_crc32", cmake_package = "xz_check_crc32", cmake_target = "LibLZMA::check_crc32", pc_name = "liblzma-check-crc32" },
        },
    }),
}
