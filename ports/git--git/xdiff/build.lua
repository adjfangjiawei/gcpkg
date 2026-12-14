return load_local("../_common.lua").atom({
    atom_name = "xdiff",
    lib_name = "git_xdiff",
    cmake_package = "git_xdiff",
    cmake_target = "Git::xdiff",
    include_deps = { "ports/openssl/crypto" },
})
