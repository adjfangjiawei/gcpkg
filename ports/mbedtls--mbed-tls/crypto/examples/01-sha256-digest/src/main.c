#include <mbedtls/sha256.h>
#include <stdio.h>

int main(void) {
    unsigned char out[32] = {0};
    if (mbedtls_sha256((const unsigned char *)"abc", 3, out, 0) != 0) {
        fprintf(stderr, "mbedtls_sha256 failed\n");
        return 1;
    }
    printf("mbedcrypto sha256(abc)=%02x%02x%02x%02x\n", out[0], out[1], out[2], out[3]);
    return (out[0] == 0xba && out[1] == 0x78 && out[2] == 0x16 && out[3] == 0xbf) ? 0 : 2;
}
