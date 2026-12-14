return load_local("../_common.lua").atom({
    atom_name = "ewah",
    lib_name = "git_ewah",
    cmake_package = "git_ewah",
    cmake_target = "Git::ewah",
    include_deps = {},
})
