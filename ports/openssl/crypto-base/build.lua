local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-base",
    lib_name = "ossl_crypto_base",
    cmake_package = "OpenSSLCryptoBase",
    cmake_target = "OpenSSL::CryptoBase",
    pc_name = "openssl_crypto_base",
    description = "OpenSSL atomic core crypto runtime and containers",
}
