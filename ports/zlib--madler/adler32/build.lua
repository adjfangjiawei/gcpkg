local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "adler32",
        lib_name = "z_adler32",
        cmake_package = "zlib_adler32",
        cmake_target = "adler32",
        pc_name = "zlib-adler32",
        pc_description = "Atomic Adler-32 checksum algorithm",
        sources = { "adler32.c" },
        deps = {
            { id = "ports/zlib--madler/zutil", lib = "z_zutil", cmake_package = "zlib_zutil", cmake_target = "ZLIB::zutil", pc_name = "zlib-zutil" },
        },
    }),
}
