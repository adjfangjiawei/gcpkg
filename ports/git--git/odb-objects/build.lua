return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "odb-objects",
    lib_name = "git_odb_objects",
    cmake_package = "git_odb_objects",
    cmake_target = "Git::odb_objects",
    include_deps = { "ports/openssl/crypto", "ports/zlib--madler/libz" },
})
