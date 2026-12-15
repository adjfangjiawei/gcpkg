#include <blake2.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>

int main(void) {
    uint8_t digest[BLAKE2S_OUTBYTES];
    const char *msg = "gcpkg-libb2-atomic";
    blake2sp_state st;
    if (blake2sp_init(&st, sizeof(digest)) != 0) return 1;
    if (blake2sp_update(&st, (const uint8_t *)msg, strlen(msg)) != 0) return 2;
    if (blake2sp_final(&st, digest, sizeof(digest)) != 0) return 3;
    int nonzero = 0;
    printf("blake2sp=");
    for (size_t i = 0; i < sizeof(digest); ++i) {
        if (digest[i] != 0) nonzero = 1;
        printf("%02x", digest[i]);
    }
    printf("\n");
    return nonzero ? 0 : 4;
}
