local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-modes",
    lib_name = "ossl_crypto_modes",
    cmake_package = "OpenSSLCryptoModes",
    cmake_target = "OpenSSL::CryptoModes",
    pc_name = "openssl_crypto_modes",
    description = "OpenSSL atomic block cipher modes",
}
