return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "xdiff",
    lib_name = "git_xdiff",
    cmake_package = "git_xdiff",
    cmake_target = "Git::xdiff",
    include_deps = { "ports/openssl/crypto" },
})
