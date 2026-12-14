local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-chacha",
    lib_name = "ossl_crypto_chacha",
    cmake_package = "OpenSSLCryptoChaCha",
    cmake_target = "OpenSSL::CryptoChaCha",
    pc_name = "openssl_crypto_chacha",
    description = "OpenSSL atomic ChaCha20 and Poly1305 algorithms",
}
