#include <lzfse.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *src = "Apple LZFSE compression test repeated repeated repeated repeated!";
    size_t slen = strlen(src);
    unsigned char comp[256], dec[256];
    size_t clen = lzfse_encode_buffer(comp, sizeof(comp), (const unsigned char *)src, slen, NULL);
    size_t dlen = lzfse_decode_buffer(dec, sizeof(dec), comp, clen, NULL);
    printf("lzfse in=%zu comp=%zu dec=%zu\n", slen, clen, dlen);
    return (clen > 0 && dlen == slen && memcmp(src, dec, slen) == 0) ? 0 : 1;
}
