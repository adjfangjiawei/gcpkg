#include <assert.h>
#include <bzlib.h>
#include <stdio.h>
#include <string.h>
int main(void) {
    char src[] = "atomic libbz2 buffer compression test -- repeated repeated repeated!";
    unsigned int slen = (unsigned int)strlen(src);
    char comp[512], decomp[512];
    unsigned int clen = sizeof(comp), dlen = sizeof(decomp);
    assert(BZ2_bzBuffToBuffCompress(comp, &clen, src, slen, 5, 0, 0) == BZ_OK);
    assert(BZ2_bzBuffToBuffDecompress(decomp, &dlen, comp, clen, 0, 0) == BZ_OK);
    assert(dlen == slen && memcmp(src, decomp, slen) == 0);
    printf("libbz2 roundtrip %u -> %u -> %u bytes (ver=%s)\n", slen, clen, dlen, BZ2_bzlibVersion());
    return 0;
}
