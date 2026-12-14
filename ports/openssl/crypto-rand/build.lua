local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-rand",
    lib_name = "ossl_crypto_rand",
    cmake_package = "OpenSSLCryptoRand",
    cmake_target = "OpenSSL::CryptoRand",
    pc_name = "openssl_crypto_rand",
    description = "OpenSSL atomic RAND, DRBG, and entropy seeding",
}
