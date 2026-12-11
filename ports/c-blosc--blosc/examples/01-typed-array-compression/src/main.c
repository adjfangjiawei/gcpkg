#include <assert.h>
#include <blosc.h>
#include <stdio.h>

int main(void) {
    blosc_init();
    blosc_set_nthreads(2);
    float data[256], out[256];
    for (int i = 0; i < 256; ++i) data[i] = (float)i * 0.5f;
    char compressed[sizeof(data) + BLOSC_MAX_OVERHEAD];
    int csize = blosc_compress(5, BLOSC_SHUFFLE, sizeof(float), sizeof(data), data, compressed, sizeof(compressed));
    assert(csize > 0);
    int dsize = blosc_decompress(compressed, out, sizeof(out));
    assert(dsize == (int)sizeof(data) && out[100] == 50.0f);
    printf("c-blosc float[256]: %zu -> %d -> %d bytes (ver=%s)\n",
           sizeof(data), csize, dsize, blosc_get_version_string());
    blosc_destroy();
    return 0;
}
