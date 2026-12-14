return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "diff-grep",
    lib_name = "git_diff_grep",
    cmake_package = "git_diff_grep",
    cmake_target = "Git::diff_grep",
    include_deps = { "ports/openssl/crypto", "ports/zlib--madler/libz", "ports/pcre2--pcre2project/pcre2-8" },
})
