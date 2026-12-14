local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "crc32",
        lib_name = "z_crc32",
        cmake_package = "zlib_crc32",
        cmake_target = "crc32",
        pc_name = "zlib-crc32",
        pc_description = "Atomic CRC-32 checksum algorithm",
        sources = { "crc32.c" },
        deps = {
            { id = "ports/zlib--madler/zutil", lib = "z_zutil", cmake_package = "zlib_zutil", cmake_target = "ZLIB::zutil", pc_name = "zlib-zutil" },
        },
    }),
}
