#include <openssl/rand.h>
#include <stdio.h>
int main(void) {
    unsigned char b[8];
    RAND_bytes(b, sizeof(b));
    printf("CMake boringssl-crypto RAND=%02x%02x\n", b[0], b[1]);
    return 0;
}
