#include <assert.h>
#include <openssl/hmac.h>
#include <openssl/sha.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *msg = "boringssl-crypto atomic test";
    unsigned char digest[SHA256_DIGEST_LENGTH];
    SHA256((const unsigned char *)msg, strlen(msg), digest);
    unsigned int maclen = 0;
    unsigned char mac[EVP_MAX_MD_SIZE];
    assert(HMAC(EVP_sha256(), "key", 3, (const unsigned char *)msg, strlen(msg), mac, &maclen) != NULL);
    assert(maclen == 32);
    printf("BoringSSL SHA256=%02x%02x%02x%02x HMAC=%02x%02x%02x%02x\n",
           digest[0], digest[1], digest[2], digest[3], mac[0], mac[1], mac[2], mac[3]);
    return 0;
}
