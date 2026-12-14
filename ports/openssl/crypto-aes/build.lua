local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-aes",
    lib_name = "ossl_crypto_aes",
    cmake_package = "OpenSSLCryptoAES",
    cmake_target = "OpenSSL::CryptoAES",
    pc_name = "openssl_crypto_aes",
    description = "OpenSSL atomic AES, ARIA, Camellia, SM4, and SEED ciphers",
}
