local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "bcj-riscv",
        lib_name = "lzma_bcj_riscv",
        cmake_package = "xz_bcj_riscv",
        cmake_target = "bcj_riscv",
        pc_name = "liblzma-bcj-riscv",
        pc_description = "Atomic liblzma RISC-V BCJ filter",
        sources = { "src/liblzma/simple/riscv.c" },
        defines = { "HAVE_ENCODER_RISCV", "HAVE_DECODER_RISCV" },
        deps = {
            { id = "ports/xz--tukaani-project/bcj-core", lib = "lzma_bcj_core", cmake_package = "xz_bcj_core", cmake_target = "LibLZMA::bcj_core", pc_name = "liblzma-bcj-core" },
        },
    }),
}
