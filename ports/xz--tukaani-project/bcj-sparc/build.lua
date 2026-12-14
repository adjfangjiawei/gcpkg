local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "bcj-sparc",
        lib_name = "lzma_bcj_sparc",
        cmake_package = "xz_bcj_sparc",
        cmake_target = "bcj_sparc",
        pc_name = "liblzma-bcj-sparc",
        pc_description = "Atomic liblzma SPARC BCJ filter",
        sources = { "src/liblzma/simple/sparc.c" },
        defines = { "HAVE_ENCODER_SPARC", "HAVE_DECODER_SPARC" },
        deps = {
            { id = "ports/xz--tukaani-project/bcj-core", lib = "lzma_bcj_core", cmake_package = "xz_bcj_core", cmake_target = "LibLZMA::bcj_core", pc_name = "liblzma-bcj-core" },
        },
    }),
}
