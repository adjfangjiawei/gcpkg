return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "builtins-remote",
    lib_name = "git_builtins_remote",
    cmake_package = "git_builtins_remote",
    cmake_target = "Git::builtins_remote",
    include_deps = { "ports/openssl/crypto", "ports/zlib--madler/libz", "ports/pcre2--pcre2project/pcre2-8" },
})
