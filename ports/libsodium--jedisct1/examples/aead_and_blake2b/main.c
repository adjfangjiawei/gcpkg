#include <sodium.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    if (sodium_init() < 0) return 1;
    unsigned char hash[crypto_generichash_BYTES];
    const unsigned char *msg = (const unsigned char *)"gcpkg-sodium";
    crypto_generichash(hash, sizeof(hash), msg, strlen((const char *)msg), NULL, 0);
    unsigned char pk[crypto_sign_PUBLICKEYBYTES], sk[crypto_sign_SECRETKEYBYTES];
    crypto_sign_keypair(pk, sk);
    unsigned char sig[crypto_sign_BYTES];
    crypto_sign_detached(sig, NULL, msg, strlen((const char *)msg), sk);
    int rc = crypto_sign_verify_detached(sig, msg, strlen((const char *)msg), pk);
    printf("libsodium %s ed25519_verify=%d hash0=%02x\n", sodium_version_string(), rc, hash[0]);
    return rc == 0 ? 0 : 2;
}
