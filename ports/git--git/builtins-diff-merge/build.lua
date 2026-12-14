return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "builtins-diff-merge",
    lib_name = "git_builtins_diff_merge",
    cmake_package = "git_builtins_diff_merge",
    cmake_target = "Git::builtins_diff_merge",
    include_deps = { "ports/openssl/crypto", "ports/zlib--madler/libz", "ports/pcre2--pcre2project/pcre2-8" },
})
