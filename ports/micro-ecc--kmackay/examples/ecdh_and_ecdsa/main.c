#include <uECC.h>
#include <uECC.c>
#include <stdio.h>
#include <stdint.h>

static int det_rng(uint8_t *dest, unsigned size) {
    static uint32_t s = 0x12345678u;
    for (unsigned i = 0; i < size; ++i) { s = s * 1664525u + 1013904223u; dest[i] = (uint8_t)(s >> 24); }
    return 1;
}

int main(void) {
    uECC_set_rng(det_rng);
    const struct uECC_Curve_t *curve = uECC_secp256r1();
    uint8_t priv[32], pub[64], hash[32] = {1,2,3,4}, sig[64];
    if (!uECC_make_key(pub, priv, curve)) return 1;
    if (!uECC_sign(priv, hash, sizeof(hash), sig, curve)) return 2;
    int ok = uECC_verify(pub, hash, sizeof(hash), sig, curve);
    printf("micro-ecc verify=%d\n", ok);
    return ok == 1 ? 0 : 3;
}
