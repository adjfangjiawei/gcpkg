local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "deflate",
        lib_name = "z_deflate",
        cmake_package = "zlib_deflate",
        cmake_target = "deflate",
        pc_name = "zlib-deflate",
        pc_description = "Atomic DEFLATE compressor (deflate/trees/compress)",
        sources = { "deflate.c", "trees.c", "compress.c" },
        deps = {
            { id = "ports/zlib--madler/zutil",   lib = "z_zutil",   cmake_package = "zlib_zutil",   cmake_target = "ZLIB::zutil",   pc_name = "zlib-zutil" },
            { id = "ports/zlib--madler/adler32", lib = "z_adler32", cmake_package = "zlib_adler32", cmake_target = "ZLIB::adler32", pc_name = "zlib-adler32" },
            { id = "ports/zlib--madler/crc32",   lib = "z_crc32",   cmake_package = "zlib_crc32",   cmake_target = "ZLIB::crc32",   pc_name = "zlib-crc32" },
        },
    }),
}
