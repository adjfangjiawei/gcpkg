#include <miniz.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *src = "miniz zlib compression test! miniz zlib compression test!";
    mz_ulong slen = (mz_ulong)strlen(src), clen = 256, dlen = 256;
    unsigned char comp[256], dec[256];
    if (mz_compress(comp, &clen, (const unsigned char *)src, slen) != MZ_OK) return 1;
    if (mz_uncompress(dec, &dlen, comp, clen) != MZ_OK) return 2;
    printf("miniz %s in=%lu comp=%lu dec=%lu\n", MZ_VERSION, slen, clen, dlen);
    return (dlen == slen && memcmp(src, dec, slen) == 0) ? 0 : 3;
}
