#include <assert.h>
#include <blake3.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    // Key derivation (KDF) + keyed MAC + extensible output (XOF)
    uint8_t key[BLAKE3_KEY_LEN];
    blake3_hasher kdf;
    blake3_hasher_init_derive_key(&kdf, "gcpkg example v1 key derivation");
    blake3_hasher_update(&kdf, "master-secret", 13);
    blake3_hasher_finalize(&kdf, key, BLAKE3_KEY_LEN);

    blake3_hasher mac;
    blake3_hasher_init_keyed(&mac, key);
    blake3_hasher_update(&mac, "payload", 7);
    uint8_t xof[64];
    blake3_hasher_finalize(&mac, xof, sizeof(xof));
    assert(xof[0] != xof[32] || xof[1] != xof[33]);
    printf("BLAKE3 KDF+MAC+XOF(64B): %02x%02x%02x%02x\n", xof[0], xof[1], xof[2], xof[3]);
    return 0;
}
