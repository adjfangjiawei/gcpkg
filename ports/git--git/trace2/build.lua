return load_local("../_common.lua").atom({
    atom_name = "trace2",
    lib_name = "git_trace2",
    cmake_package = "git_trace2",
    cmake_target = "Git::trace2",
    include_deps = { "ports/openssl/crypto" },
})
