local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-evp",
    lib_name = "ossl_crypto_evp",
    cmake_package = "OpenSSLCryptoEVP",
    cmake_target = "OpenSSL::CryptoEVP",
    pc_name = "openssl_crypto_evp",
    description = "OpenSSL atomic EVP envelope API and HPKE",
}
