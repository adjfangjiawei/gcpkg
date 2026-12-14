local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "bcj-ia64",
        lib_name = "lzma_bcj_ia64",
        cmake_package = "xz_bcj_ia64",
        cmake_target = "bcj_ia64",
        pc_name = "liblzma-bcj-ia64",
        pc_description = "Atomic liblzma IA-64 BCJ filter",
        sources = { "src/liblzma/simple/ia64.c" },
        defines = { "HAVE_ENCODER_IA64", "HAVE_DECODER_IA64" },
        deps = {
            { id = "ports/xz--tukaani-project/bcj-core", lib = "lzma_bcj_core", cmake_package = "xz_bcj_core", cmake_target = "LibLZMA::bcj_core", pc_name = "liblzma-bcj-core" },
        },
    }),
}
