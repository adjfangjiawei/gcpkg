local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-md",
    lib_name = "ossl_crypto_md",
    cmake_package = "OpenSSLCryptoMD",
    cmake_target = "OpenSSL::CryptoMD",
    pc_name = "openssl_crypto_md",
    description = "OpenSSL atomic MD2/MD4/MD5/MDC2 digests",
}
