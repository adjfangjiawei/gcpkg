local common = load_local("../_common.lua")
return common.atom {
    atom_name = "crypto-openssl",
    lib_name = "ssh2_crypto_openssl",
    cmake_package = "libssh2_crypto_openssl",
    cmake_target = "libssh2::crypto_openssl",
    pc_name = "libssh2_crypto_openssl",
    description = "libssh2 atomic OpenSSL cryptographic backend",
}
