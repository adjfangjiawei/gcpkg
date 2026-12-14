return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "refs",
    lib_name = "git_refs",
    cmake_package = "git_refs",
    cmake_target = "Git::refs",
    include_deps = { "ports/openssl/crypto" },
})
