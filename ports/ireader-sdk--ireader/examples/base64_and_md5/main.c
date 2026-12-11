#include <base64.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    char enc[64] = {0};
    size_t n = base64_encode(enc, "gcpkg", 5);
    printf("ireader-sdk base64=%.*s\n", (int)n, enc);
    return (n == 8 && memcmp(enc, "Z2Nwa2c=", 8) == 0) ? 0 : 1;
}
