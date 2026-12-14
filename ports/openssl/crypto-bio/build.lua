local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-bio",
    lib_name = "ossl_crypto_bio",
    cmake_package = "OpenSSLCryptoBIO",
    cmake_target = "OpenSSL::CryptoBIO",
    pc_name = "openssl_crypto_bio",
    description = "OpenSSL atomic BIO buffered I/O and socket layer",
}
