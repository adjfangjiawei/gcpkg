#include <blake3.h>
#include <stdio.h>
int main(void) {
    printf("CMake blake3 version=%s\n", blake3_version());
    return 0;
}
