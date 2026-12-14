local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "substitute",
        lib_name_fmt = "pcre2_substitute_%d",
        cmake_package_fmt = "pcre2_substitute_%d",
        cmake_target_fmt = "substitute_%d",
        pc_name_fmt = "libpcre2-substitute-%d",
        pc_description = "Atomic PCRE2 string substitution engine",
        sources = { "src/pcre2_substitute.c" },
    }),
}
