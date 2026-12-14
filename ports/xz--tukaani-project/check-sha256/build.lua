local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "check-sha256",
        lib_name = "lzma_check_sha256",
        cmake_package = "xz_check_sha256",
        cmake_target = "check_sha256",
        pc_name = "liblzma-check-sha256",
        pc_description = "Atomic liblzma SHA-256 checksum algorithm",
        sources = { "src/liblzma/check/sha256.c" },
        defines = { "HAVE_CHECK_SHA256" },
    }),
}
