#include <blake3.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    blake3_hasher h;
    blake3_hasher_init(&h);
    const char *msg = "hello blake3 from gcpkg";
    blake3_hasher_update(&h, msg, strlen(msg));
    uint8_t out[BLAKE3_OUT_LEN];
    blake3_hasher_finalize(&h, out, BLAKE3_OUT_LEN);
    printf("BLAKE3: ");
    for (size_t i = 0; i < 8; ++i) printf("%02x", out[i]);
    printf("...\n");
    return 0;
}
