#include <assert.h>
#include <bzlib.h>
#include <stdio.h>
#include <string.h>
int main(void) {
    char src[] = "bzip2 L0 port test payload";
    char comp[256], dec[256];
    unsigned int clen = sizeof(comp), dlen = sizeof(dec);
    assert(BZ2_bzBuffToBuffCompress(comp, &clen, src, (unsigned int)strlen(src), 1, 0, 0) == BZ_OK);
    assert(BZ2_bzBuffToBuffDecompress(dec, &dlen, comp, clen, 0, 0) == BZ_OK);
    assert(dlen == strlen(src));
    printf("bzip2 L0 roundtrip OK (%s)\n", BZ2_bzlibVersion());
    return 0;
}
