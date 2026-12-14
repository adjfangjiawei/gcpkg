return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "cli-runtime",
    lib_name = "git_cli_runtime",
    cmake_package = "git_cli_runtime",
    cmake_target = "Git::cli_runtime",
    include_deps = { "ports/openssl/crypto", "ports/zlib--madler/libz" },
})
