return load_local("../_common.lua").atom({
    atom_name = "reftable",
    lib_name = "git_reftable",
    cmake_package = "git_reftable",
    cmake_target = "Git::reftable",
    include_deps = { "ports/zlib--madler/libz" },
})
