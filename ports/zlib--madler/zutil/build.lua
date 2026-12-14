local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "zutil",
        lib_name = "z_zutil",
        cmake_package = "zlib_zutil",
        cmake_target = "zutil",
        pc_name = "zlib-zutil",
        pc_description = "Atomic zlib internal utility routines (zutil.c)",
        sources = { "zutil.c" },
    }),
}
