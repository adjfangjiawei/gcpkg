#include <uECC.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static int det_rng(uint8_t *dest, unsigned size) {
    static uint32_t s = 0x12345678u;
    for (unsigned i = 0; i < size; ++i) {
        s = s * 1664525u + 1013904223u;
        dest[i] = (uint8_t)(s >> 24);
    }
    return 1;
}

int main(void) {
    uECC_set_rng(det_rng);
    const struct uECC_Curve_t *curve = uECC_secp256r1();

    /* 1. Generate Alice & Bob key pairs and verify ECDH shared secret agreement. */
    uint8_t a_priv[32], a_pub[64], b_priv[32], b_pub[64];
    uint8_t secret_ab[32], secret_ba[32];
    assert(uECC_make_key(a_pub, a_priv, curve) == 1);
    assert(uECC_make_key(b_pub, b_priv, curve) == 1);
    assert(uECC_valid_public_key(a_pub, curve) == 1);
    assert(uECC_shared_secret(b_pub, a_priv, secret_ab, curve) == 1);
    assert(uECC_shared_secret(a_pub, b_priv, secret_ba, curve) == 1);
    assert(memcmp(secret_ab, secret_ba, sizeof(secret_ab)) == 0);

    /* 2. Public-key point compression / decompression round-trip. */
    uint8_t compressed[33], decompressed[64];
    uECC_compress(a_pub, compressed, curve);
    uECC_decompress(compressed, decompressed, curve);
    assert(memcmp(a_pub, decompressed, sizeof(a_pub)) == 0);

    /* 3. ECDSA sign & verify (valid + tampered rejection). */
    uint8_t digest[32] = { 0x42, 0x13, 0x37, 0x99 };
    uint8_t sig[64];
    assert(uECC_sign(a_priv, digest, sizeof(digest), sig, curve) == 1);
    assert(uECC_verify(a_pub, digest, sizeof(digest), sig, curve) == 1);
    digest[0] ^= 0xFF;
    assert(uECC_verify(a_pub, digest, sizeof(digest), sig, curve) == 0);

    printf("micro-ecc P-256: ECDH + point-compress + ECDSA sign/verify OK\n");
    return 0;
}
