return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "strings",
    lib_name = "git_strings",
    cmake_package = "git_strings",
    cmake_target = "Git::strings",
    include_deps = { "ports/openssl/crypto" },
})
