#include <libbase64.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *src = "Hello, gcpkg SIMD base64!";
    char enc[128] = {0}, dec[128] = {0};
    size_t elen = 0, dlen = 0;
    base64_encode(src, strlen(src), enc, &elen, 0);
    int ok = base64_decode(enc, elen, dec, &dlen, 0);
    printf("enc=%.*s ok=%d\n", (int)elen, enc, ok);
    return (ok == 1 && dlen == strlen(src) && memcmp(src, dec, dlen) == 0) ? 0 : 1;
}
