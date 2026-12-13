-- Atomic `ports/openssl/crypto` (Boundary #48 — lightweight CMake, zero perl Configure/pruning).
local common = load_local("../_common.lua")
return common.component {
    lib_name = "crypto",
    pc_name = "libcrypto",
    cmake_package = "OpenSSLCrypto",
    cmake_target = "OpenSSL::Crypto",
    src_dirs = { "crypto", "providers/common", "providers/implementations" },
    install_headers = { { src = "include/openssl", dst = "openssl" } },
}
