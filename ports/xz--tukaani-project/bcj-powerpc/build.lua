local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "bcj-powerpc",
        lib_name = "lzma_bcj_powerpc",
        cmake_package = "xz_bcj_powerpc",
        cmake_target = "bcj_powerpc",
        pc_name = "liblzma-bcj-powerpc",
        pc_description = "Atomic liblzma PowerPC BCJ filter",
        sources = { "src/liblzma/simple/powerpc.c" },
        defines = { "HAVE_ENCODER_POWERPC", "HAVE_DECODER_POWERPC" },
        deps = {
            { id = "ports/xz--tukaani-project/bcj-core", lib = "lzma_bcj_core", cmake_package = "xz_bcj_core", cmake_target = "LibLZMA::bcj_core", pc_name = "liblzma-bcj-core" },
        },
    }),
}
