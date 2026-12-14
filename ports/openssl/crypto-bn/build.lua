local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-bn",
    lib_name = "ossl_crypto_bn",
    cmake_package = "OpenSSLCryptoBN",
    cmake_target = "OpenSSL::CryptoBN",
    pc_name = "openssl_crypto_bn",
    description = "OpenSSL atomic big-number arithmetic and FFC",
}
