local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-hmac",
    lib_name = "ossl_crypto_hmac",
    cmake_package = "OpenSSLCryptoHMAC",
    cmake_target = "OpenSSL::CryptoHMAC",
    pc_name = "openssl_crypto_hmac",
    description = "OpenSSL atomic HMAC, CMAC, GMAC, KMAC, and SipHash MACs",
}
