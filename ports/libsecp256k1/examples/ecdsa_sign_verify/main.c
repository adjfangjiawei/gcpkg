#include <secp256k1.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    secp256k1_context *ctx = secp256k1_context_create(SECP256K1_CONTEXT_NONE);
    unsigned char seckey[32];
    memset(seckey, 0x11, 32);
    unsigned char msg[32];
    memset(msg, 0x42, 32);
    secp256k1_pubkey pk;
    secp256k1_ecdsa_signature sig;
    if (!secp256k1_ec_pubkey_create(ctx, &pk, seckey)) return 1;
    if (!secp256k1_ecdsa_sign(ctx, &sig, msg, seckey, NULL, NULL)) return 2;
    int ok = secp256k1_ecdsa_verify(ctx, &sig, msg, &pk);
    printf("secp256k1 ecdsa verify=%d\n", ok);
    secp256k1_context_destroy(ctx);
    return ok == 1 ? 0 : 3;
}
