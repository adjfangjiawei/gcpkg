#include <cassert>
#include <cstring>
#include <iostream>
#include <openssl/pki/verify.h>
#include <openssl/ripemd.h>
#include <openssl/sha.h>
#include <openssl/ssl.h>

int main() {
    unsigned char sha[SHA256_DIGEST_LENGTH];
    SHA256(reinterpret_cast<const unsigned char *>("gcpkg"), 5, sha);

    SSL_CTX *ctx = SSL_CTX_new(TLS_client_method());
    assert(ctx != nullptr);
    SSL_CTX_free(ctx);

    bssl::CertPool pool;
    bssl::CertificateVerifyOptions opts;
    opts.key_purpose = bssl::CertificateVerifyOptions::KeyPurpose::SERVER_AUTH;
    assert(opts.key_purpose == bssl::CertificateVerifyOptions::KeyPurpose::SERVER_AUTH);

    unsigned char rmd[RIPEMD160_DIGEST_LENGTH];
    assert(RIPEMD160(reinterpret_cast<const unsigned char *>("abc"), 3, rmd) != nullptr);
    assert(rmd[0] == 0x8e && rmd[1] == 0xb2);

    std::cout << "boringssl umbrella OK sha256[0]=" << std::hex << static_cast<int>(sha[0])
              << " rmd[0]=" << static_cast<int>(rmd[0]) << "\n";
    return 0;
}
