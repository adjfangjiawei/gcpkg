return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "index-tree",
    lib_name = "git_index_tree",
    cmake_package = "git_index_tree",
    cmake_target = "Git::index_tree",
    include_deps = { "ports/openssl/crypto", "ports/zlib--madler/libz" },
})
