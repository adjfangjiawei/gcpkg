#include <lzfse.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *msg = "lzfse umbrella check lzfse umbrella check";
    unsigned char c[256], d[256];
    size_t cl = lzfse_encode_buffer(c, sizeof(c), (const unsigned char *)msg, strlen(msg), NULL);
    size_t dl = lzfse_decode_buffer(d, sizeof(d), c, cl, NULL);
    printf("lzfse umbrella encoded=%zu decoded=%zu\n", cl, dl);
    return (dl == strlen(msg) && memcmp(msg, d, dl) == 0) ? 0 : 1;
}
