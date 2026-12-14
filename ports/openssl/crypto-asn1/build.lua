local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-asn1",
    lib_name = "ossl_crypto_asn1",
    cmake_package = "OpenSSLCryptoASN1",
    cmake_target = "OpenSSL::CryptoASN1",
    pc_name = "openssl_crypto_asn1",
    description = "OpenSSL atomic ASN.1 DER/BER engine",
}
