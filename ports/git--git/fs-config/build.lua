return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "fs-config",
    lib_name = "git_fs_config",
    cmake_package = "git_fs_config",
    cmake_target = "Git::fs_config",
    include_deps = { "ports/openssl/crypto" },
})
