local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "gzio",
        lib_name = "z_gzio",
        cmake_package = "zlib_gzio",
        cmake_target = "gzio",
        pc_name = "zlib-gzio",
        pc_description = "Atomic gzip file stream I/O (gzlib/gzread/gzwrite/gzclose)",
        sources = { "gzlib.c", "gzread.c", "gzwrite.c", "gzclose.c" },
        deps = {
            { id = "ports/zlib--madler/deflate", lib = "z_deflate", cmake_package = "zlib_deflate", cmake_target = "ZLIB::deflate", pc_name = "zlib-deflate" },
            { id = "ports/zlib--madler/inflate", lib = "z_inflate", cmake_package = "zlib_inflate", cmake_target = "ZLIB::inflate", pc_name = "zlib-inflate" },
        },
    }),
}
