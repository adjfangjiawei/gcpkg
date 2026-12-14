return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "builtins-odb-admin",
    lib_name = "git_builtins_odb_admin",
    cmake_package = "git_builtins_odb_admin",
    cmake_target = "Git::builtins_odb_admin",
    include_deps = { "ports/openssl/crypto", "ports/zlib--madler/libz", "ports/pcre2--pcre2project/pcre2-8" },
})
