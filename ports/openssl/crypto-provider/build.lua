local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-provider",
    lib_name = "ossl_crypto_provider",
    cmake_package = "OpenSSLCryptoProvider",
    cmake_target = "OpenSSL::CryptoProvider",
    pc_name = "openssl_crypto_provider",
    description = "OpenSSL atomic provider framework, base/null providers, and common DER/codec utilities",
}
