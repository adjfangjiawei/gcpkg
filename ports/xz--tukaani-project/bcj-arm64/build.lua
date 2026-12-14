local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "bcj-arm64",
        lib_name = "lzma_bcj_arm64",
        cmake_package = "xz_bcj_arm64",
        cmake_target = "bcj_arm64",
        pc_name = "liblzma-bcj-arm64",
        pc_description = "Atomic liblzma ARM64 BCJ filter",
        sources = { "src/liblzma/simple/arm64.c" },
        defines = { "HAVE_ENCODER_ARM64", "HAVE_DECODER_ARM64" },
        deps = {
            { id = "ports/xz--tukaani-project/bcj-core", lib = "lzma_bcj_core", cmake_package = "xz_bcj_core", cmake_target = "LibLZMA::bcj_core", pc_name = "liblzma-bcj-core" },
        },
    }),
}
