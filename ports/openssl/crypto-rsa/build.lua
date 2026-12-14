local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-rsa",
    lib_name = "ossl_crypto_rsa",
    cmake_package = "OpenSSLCryptoRSA",
    cmake_target = "OpenSSL::CryptoRSA",
    pc_name = "openssl_crypto_rsa",
    description = "OpenSSL atomic RSA asymmetric cryptography",
}
