#include <zstd.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char src[] = "gcpkg zstd compression roundtrip test payload";
    char comp[256], out[256];
    size_t csize = ZSTD_compress(comp, sizeof(comp), src, sizeof(src), 1);
    if (ZSTD_isError(csize)) return 1;
    size_t dsize = ZSTD_decompress(out, sizeof(out), comp, csize);
    if (ZSTD_isError(dsize)) return 2;
    printf("zstd %s in=%zu comp=%zu out=%zu\n", ZSTD_versionString(), sizeof(src), csize, dsize);
    return (dsize == sizeof(src) && memcmp(src, out, sizeof(src)) == 0) ? 0 : 3;
}
