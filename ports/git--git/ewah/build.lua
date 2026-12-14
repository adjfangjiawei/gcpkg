return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "ewah",
    lib_name = "git_ewah",
    cmake_package = "git_ewah",
    cmake_target = "Git::ewah",
    include_deps = {},
})
