local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "bcj-armthumb",
        lib_name = "lzma_bcj_armthumb",
        cmake_package = "xz_bcj_armthumb",
        cmake_target = "bcj_armthumb",
        pc_name = "liblzma-bcj-armthumb",
        pc_description = "Atomic liblzma ARM-Thumb BCJ filter",
        sources = { "src/liblzma/simple/armthumb.c" },
        defines = { "HAVE_ENCODER_ARMTHUMB", "HAVE_DECODER_ARMTHUMB" },
        deps = {
            { id = "ports/xz--tukaani-project/bcj-core", lib = "lzma_bcj_core", cmake_package = "xz_bcj_core", cmake_target = "LibLZMA::bcj_core", pc_name = "liblzma-bcj-core" },
        },
    }),
}
