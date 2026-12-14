return load_local("../_common.lua").atom({
    atom_name = "containers",
    lib_name = "git_containers",
    cmake_package = "git_containers",
    cmake_target = "Git::containers",
    include_deps = { "ports/openssl/crypto" },
})
