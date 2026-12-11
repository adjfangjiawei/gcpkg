#include <lz4.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *src = "lz4 fast compression test! lz4 fast compression test! lz4 fast compression test!";
    int src_len = (int)strlen(src);
    char comp[256], dec[256];
    int clen = LZ4_compress_default(src, comp, src_len, sizeof(comp));
    int dlen = LZ4_decompress_safe(comp, dec, clen, sizeof(dec));
    printf("lz4 %s in=%d comp=%d dec=%d\n", LZ4_versionString(), src_len, clen, dlen);
    return (clen > 0 && dlen == src_len && memcmp(src, dec, (size_t)src_len) == 0) ? 0 : 1;
}
