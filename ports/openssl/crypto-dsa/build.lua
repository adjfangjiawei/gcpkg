local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-dsa",
    lib_name = "ossl_crypto_dsa",
    cmake_package = "OpenSSLCryptoDSA",
    cmake_target = "OpenSSL::CryptoDSA",
    pc_name = "openssl_crypto_dsa",
    description = "OpenSSL atomic DSA signature algorithm",
}
