#include <assert.h>
#include <openssl/ripemd.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *msg = "abc";
    unsigned char out[RIPEMD160_DIGEST_LENGTH];
    assert(RIPEMD160((const unsigned char *)msg, strlen(msg), out) != NULL);
    assert(out[0] == 0x8e && out[1] == 0xb2 && out[2] == 0x08 && out[3] == 0xf7);
    printf("boringssl-decrepit OK ripemd160=%02x%02x%02x%02x\n", out[0], out[1], out[2], out[3]);
    return 0;
}
