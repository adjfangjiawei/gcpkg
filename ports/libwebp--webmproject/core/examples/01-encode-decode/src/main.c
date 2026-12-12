#include <webp/decode.h>
#include <webp/encode.h>
#include <stdio.h>
#include <stdint.h>

int main(void) {
    uint8_t rgba[16 * 16 * 4];
    for (int i = 0; i < 16 * 16; ++i) {
        rgba[i * 4 + 0] = (uint8_t)(i & 255);
        rgba[i * 4 + 1] = 120;
        rgba[i * 4 + 2] = 200;
        rgba[i * 4 + 3] = 255;
    }
    uint8_t *out = NULL;
    size_t sz = WebPEncodeLosslessRGBA(rgba, 16, 16, 16 * 4, &out);
    if (sz == 0 || !out) return 1;

    int w = 0, h = 0;
    uint8_t *dec = WebPDecodeRGBA(out, sz, &w, &h);
    WebPFree(out);
    if (!dec || w != 16 || h != 16) { WebPFree(dec); return 2; }
    int match = (dec[0] == 0 && dec[1] == 120 && dec[2] == 200 && dec[3] == 255);
    WebPFree(dec);
    printf("libwebp core OK enc_bytes=%zu dims=%dx%d\n", sz, w, h);
    return match ? 0 : 3;
}
