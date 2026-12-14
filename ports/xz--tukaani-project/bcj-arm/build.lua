local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "bcj-arm",
        lib_name = "lzma_bcj_arm",
        cmake_package = "xz_bcj_arm",
        cmake_target = "bcj_arm",
        pc_name = "liblzma-bcj-arm",
        pc_description = "Atomic liblzma ARM BCJ filter",
        sources = { "src/liblzma/simple/arm.c" },
        defines = { "HAVE_ENCODER_ARM", "HAVE_DECODER_ARM" },
        deps = {
            { id = "ports/xz--tukaani-project/bcj-core", lib = "lzma_bcj_core", cmake_package = "xz_bcj_core", cmake_target = "LibLZMA::bcj_core", pc_name = "liblzma-bcj-core" },
        },
    }),
}
