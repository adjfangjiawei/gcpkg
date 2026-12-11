#include <lzo/lzo1x.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    if (lzo_init() != LZO_E_OK) return 1;
    const char *src = "lzo1x compression test! lzo1x compression test! lzo1x compression test!";
    lzo_uint slen = strlen(src), clen = 0, dlen = 0;
    unsigned char comp[512], dec[512];
    static lzo_align_t wrkmem[(LZO1X_1_MEM_COMPRESS + sizeof(lzo_align_t) - 1) / sizeof(lzo_align_t)];
    if (lzo1x_1_compress((const unsigned char *)src, slen, comp, &clen, wrkmem) != LZO_E_OK) return 2;
    if (lzo1x_decompress(comp, clen, dec, &dlen, NULL) != LZO_E_OK) return 3;
    printf("lzo %s in=%lu comp=%lu dec=%lu\n", lzo_version_string(), (unsigned long)slen, (unsigned long)clen, (unsigned long)dlen);
    return (dlen == slen && memcmp(src, dec, slen) == 0) ? 0 : 4;
}
