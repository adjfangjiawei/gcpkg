local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-ec",
    lib_name = "ossl_crypto_ec",
    cmake_package = "OpenSSLCryptoEC",
    cmake_target = "OpenSSL::CryptoEC",
    pc_name = "openssl_crypto_ec",
    description = "OpenSSL atomic elliptic curve, EdDSA/X25519, and SM2 algorithms",
}
