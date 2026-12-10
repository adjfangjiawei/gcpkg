#include <assert.h>
#include <openssl/aead.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    uint8_t key[16] = {1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16};
    uint8_t nonce[12] = {0};
    const char *pt = "hello AEAD AES-128-GCM";
    uint8_t ct[128], out[128];
    size_t ct_len = 0, out_len = 0;
    EVP_AEAD_CTX ctx;
    assert(EVP_AEAD_CTX_init(&ctx, EVP_aead_aes_128_gcm(), key, sizeof(key), EVP_AEAD_DEFAULT_TAG_LENGTH, NULL));
    assert(EVP_AEAD_CTX_seal(&ctx, ct, &ct_len, sizeof(ct), nonce, sizeof(nonce), (const uint8_t *)pt, strlen(pt), NULL, 0));
    assert(EVP_AEAD_CTX_open(&ctx, out, &out_len, sizeof(out), nonce, sizeof(nonce), ct, ct_len, NULL, 0));
    assert(out_len == strlen(pt) && memcmp(out, pt, out_len) == 0);
    EVP_AEAD_CTX_cleanup(&ctx);
    printf("BoringSSL AEAD AES-128-GCM roundtrip OK (ct=%zu B)\n", ct_len);
    return 0;
}
