return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "odb-pack",
    lib_name = "git_odb_pack",
    cmake_package = "git_odb_pack",
    cmake_target = "Git::odb_pack",
    include_deps = { "ports/openssl/crypto", "ports/zlib--madler/libz", "ports/pcre2--pcre2project/pcre2-8" },
})
