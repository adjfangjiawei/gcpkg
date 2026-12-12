#define QOI_IMPLEMENTATION
#include <qoi.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void) {
    /* Encode an 8x8 RGBA pattern exercising QOI runs, diffs, and luma ops. */
    const unsigned int W = 8, H = 8;
    unsigned char rgba[8 * 8 * 4];
    for (unsigned int y = 0; y < H; y++) {
        for (unsigned int x = 0; x < W; x++) {
            size_t idx = (y * W + x) * 4;
            rgba[idx + 0] = (unsigned char)(x * 32);
            rgba[idx + 1] = (unsigned char)(y * 32);
            rgba[idx + 2] = (unsigned char)((x + y) * 16);
            rgba[idx + 3] = (y < 4) ? 255 : 180;
        }
    }

    qoi_desc desc = { W, H, 4, QOI_SRGB };
    int encoded_len = 0;
    unsigned char *encoded = (unsigned char *)qoi_encode(rgba, &desc, &encoded_len);
    assert(encoded != NULL && encoded_len > 14);
    assert(memcmp(encoded, "qoif", 4) == 0);

    qoi_desc out_desc = { 0 };
    void *decoded = qoi_decode(encoded, encoded_len, &out_desc, 4);
    assert(decoded != NULL);
    assert(out_desc.width == W && out_desc.height == H && out_desc.channels == 4);
    assert(memcmp(rgba, decoded, sizeof(rgba)) == 0);

    qoi_desc rgb_desc = { 0 };
    unsigned char *rgb = (unsigned char *)qoi_decode(encoded, encoded_len, &rgb_desc, 3);
    assert(rgb != NULL && rgb[0] == rgba[0] && rgb[1] == rgba[1] && rgb[2] == rgba[2]);

    printf("qoi/headers 8x8 RGBA: raw=%zu -> encoded=%d bytes (lossless roundtrip OK)\n",
           sizeof(rgba), encoded_len);
    free(rgb);
    free(decoded);
    free(encoded);
    return 0;
}
