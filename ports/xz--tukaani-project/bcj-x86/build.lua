local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "bcj-x86",
        lib_name = "lzma_bcj_x86",
        cmake_package = "xz_bcj_x86",
        cmake_target = "bcj_x86",
        pc_name = "liblzma-bcj-x86",
        pc_description = "Atomic liblzma x86 BCJ filter",
        sources = { "src/liblzma/simple/x86.c" },
        defines = { "HAVE_ENCODER_X86", "HAVE_DECODER_X86" },
        deps = {
            { id = "ports/xz--tukaani-project/bcj-core", lib = "lzma_bcj_core", cmake_package = "xz_bcj_core", cmake_target = "LibLZMA::bcj_core", pc_name = "liblzma-bcj-core" },
        },
    }),
}
