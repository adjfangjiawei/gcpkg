local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-dh",
    lib_name = "ossl_crypto_dh",
    cmake_package = "OpenSSLCryptoDH",
    cmake_target = "OpenSSL::CryptoDH",
    pc_name = "openssl_crypto_dh",
    description = "OpenSSL atomic Diffie-Hellman key exchange",
}
