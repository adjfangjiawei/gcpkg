local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-pkcs",
    lib_name = "ossl_crypto_pkcs",
    cmake_package = "OpenSSLCryptoPKCS",
    cmake_target = "OpenSSL::CryptoPKCS",
    pc_name = "openssl_crypto_pkcs",
    description = "OpenSSL atomic PKCS#7, PKCS#12, CMS, and ESS engine",
}
