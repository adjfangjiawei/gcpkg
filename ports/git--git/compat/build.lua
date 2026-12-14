return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "compat",
    lib_name = "git_compat",
    cmake_package = "git_compat",
    cmake_target = "Git::compat",
    include_deps = { "ports/zlib--madler/libz", "ports/openssl/crypto" },
})
