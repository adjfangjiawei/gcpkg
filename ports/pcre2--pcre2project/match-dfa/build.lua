local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "match-dfa",
        lib_name_fmt = "pcre2_match_dfa_%d",
        cmake_package_fmt = "pcre2_match_dfa_%d",
        cmake_target_fmt = "match_dfa_%d",
        pc_name_fmt = "libpcre2-match-dfa-%d",
        pc_description = "Atomic PCRE2 DFA matcher",
        sources = { "src/pcre2_dfa_match.c" },
    }),
}
