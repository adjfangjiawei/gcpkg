local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "serialize",
        lib_name_fmt = "pcre2_serialize_%d",
        cmake_package_fmt = "pcre2_serialize_%d",
        cmake_target_fmt = "serialize_%d",
        pc_name_fmt = "libpcre2-serialize-%d",
        pc_description = "Atomic PCRE2 compiled pattern serializer",
        sources = { "src/pcre2_serialize.c" },
    }),
}
