local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "jit",
        lib_name_fmt = "pcre2_jit_%d",
        cmake_package_fmt = "pcre2_jit_%d",
        cmake_target_fmt = "jit_%d",
        pc_name_fmt = "libpcre2-jit-%d",
        pc_description = "Atomic PCRE2 SLJIT native JIT compiler and matcher",
        sources = {
            "src/pcre2_jit_compile.c",
            "src/pcre2_jit_match.c",
            "src/pcre2_jit_misc.c",
        },
    }),
}
