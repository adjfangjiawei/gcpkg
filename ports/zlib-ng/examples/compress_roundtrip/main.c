#include <zlib.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const Bytef src[] = "gcpkg zlib-ng compat roundtrip test payload";
    uLong src_len = (uLong)sizeof(src);
    Bytef comp[256], out[256];
    uLongf comp_len = sizeof(comp), out_len = sizeof(out);
    if (compress2(comp, &comp_len, src, src_len, Z_BEST_SPEED) != Z_OK) return 1;
    if (uncompress(out, &out_len, comp, comp_len) != Z_OK) return 2;
    printf("zlib-ng %s in=%lu comp=%lu out=%lu\n", zlibVersion(), src_len, comp_len, out_len);
    return (out_len == src_len && memcmp(src, out, src_len) == 0) ? 0 : 3;
}
