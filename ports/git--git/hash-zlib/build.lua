return load_local("../_common.lua").atom({
    atom_name = "hash-zlib",
    lib_name = "git_hash_zlib",
    cmake_package = "git_hash_zlib",
    cmake_target = "Git::hash_zlib",
    include_deps = { "ports/openssl/crypto", "ports/zlib--madler/libz" },
})
