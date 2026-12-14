local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-des",
    lib_name = "ossl_crypto_des",
    cmake_package = "OpenSSLCryptoDES",
    cmake_target = "OpenSSL::CryptoDES",
    pc_name = "openssl_crypto_des",
    description = "OpenSSL atomic DES, 3DES, Blowfish, CAST5, IDEA, and RC ciphers",
}
