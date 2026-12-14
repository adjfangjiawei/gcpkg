local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "rangecoder",
        lib_name = "lzma_rangecoder",
        cmake_package = "xz_rangecoder",
        cmake_target = "rangecoder",
        pc_name = "liblzma-rangecoder",
        pc_description = "Atomic liblzma range coder price tables",
        sources = { "src/liblzma/rangecoder/price_table.c" },
    }),
}
