local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "check-crc32",
        lib_name = "lzma_check_crc32",
        cmake_package = "xz_check_crc32",
        cmake_target = "check_crc32",
        pc_name = "liblzma-check-crc32",
        pc_description = "Atomic liblzma CRC-32 checksum algorithm",
        sources = { "src/liblzma/check/crc32_fast.c" },
        defines = { "HAVE_CHECK_CRC32" },
    }),
}
