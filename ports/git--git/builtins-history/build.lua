return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "builtins-history",
    lib_name = "git_builtins_history",
    cmake_package = "git_builtins_history",
    cmake_target = "Git::builtins_history",
    include_deps = { "ports/openssl/crypto", "ports/zlib--madler/libz", "ports/pcre2--pcre2project/pcre2-8" },
})
