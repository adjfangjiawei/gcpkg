local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-sha",
    lib_name = "ossl_crypto_sha",
    cmake_package = "OpenSSLCryptoSHA",
    cmake_target = "OpenSSL::CryptoSHA",
    pc_name = "openssl_crypto_sha",
    description = "OpenSSL atomic SHA-1/SHA-2/SHA-3, SM3, BLAKE2, RIPEMD, and Whirlpool digests",
}
