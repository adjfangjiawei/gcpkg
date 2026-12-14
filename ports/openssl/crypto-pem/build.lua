local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-pem",
    lib_name = "ossl_crypto_pem",
    cmake_package = "OpenSSLCryptoPEM",
    cmake_target = "OpenSSL::CryptoPEM",
    pc_name = "openssl_crypto_pem",
    description = "OpenSSL atomic PEM encoder/decoder",
}
