#include <blosc2.h>
#include <stdint.h>
#include <stdio.h>

int main(void) {
    blosc2_init();
    int32_t src[128], dst[128];
    uint8_t comp[1024];
    for (int i = 0; i < 128; ++i) src[i] = i * 3;
    int csize = blosc2_compress(5, BLOSC_SHUFFLE, sizeof(int32_t), src, sizeof(src), comp, sizeof(comp));
    int dsize = (csize > 0) ? blosc2_decompress(comp, dst, sizeof(dst)) : -1;
    blosc2_destroy();
    printf("c-blosc2 %s csize=%d dsize=%d\n", blosc2_get_version_string(), csize, dsize);
    return (csize > 0 && dsize == (int)sizeof(src) && dst[42] == 126) ? 0 : 1;
}
