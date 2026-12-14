local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "match-interp",
        lib_name_fmt = "pcre2_match_interp_%d",
        cmake_package_fmt = "pcre2_match_interp_%d",
        cmake_target_fmt = "match_interp_%d",
        pc_name_fmt = "libpcre2-match-interp-%d",
        pc_description = "Atomic PCRE2 interpreter matcher",
        sources = {
            "src/pcre2_match.c",
            "src/pcre2_match_data.c",
            "src/pcre2_substring.c",
        },
    }),
}
