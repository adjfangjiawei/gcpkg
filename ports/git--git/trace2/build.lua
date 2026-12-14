return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "trace2",
    lib_name = "git_trace2",
    cmake_package = "git_trace2",
    cmake_target = "Git::trace2",
    include_deps = { "ports/openssl/crypto" },
})
