local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-x509",
    lib_name = "ossl_crypto_x509",
    cmake_package = "OpenSSLCryptoX509",
    cmake_target = "OpenSSL::CryptoX509",
    pc_name = "openssl_crypto_x509",
    description = "OpenSSL atomic X.509, OCSP, CT, CMP, CRMF, and TS engine",
}
