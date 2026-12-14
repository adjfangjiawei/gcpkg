local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "check-crc64",
        lib_name = "lzma_check_crc64",
        cmake_package = "xz_check_crc64",
        cmake_target = "check_crc64",
        pc_name = "liblzma-check-crc64",
        pc_description = "Atomic liblzma CRC-64 checksum algorithm",
        sources = { "src/liblzma/check/crc64_fast.c" },
        defines = { "HAVE_CHECK_CRC64" },
    }),
}
