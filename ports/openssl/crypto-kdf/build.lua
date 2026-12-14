local common = load_local("../_common.lua")
return common.crypto_atom {
    atom_name = "crypto-kdf",
    lib_name = "ossl_crypto_kdf",
    cmake_package = "OpenSSLCryptoKDF",
    cmake_target = "OpenSSL::CryptoKDF",
    pc_name = "openssl_crypto_kdf",
    description = "OpenSSL atomic KDF algorithms (HKDF, PBKDF2, Scrypt, Argon2, TLS1-PRF)",
}
