#define STB_IMAGE_WRITE_IMPLEMENTATION
#define STB_IMAGE_IMPLEMENTATION
#define STB_IMAGE_RESIZE_IMPLEMENTATION
#define STB_SPRINTF_IMPLEMENTATION
#include <stb_image_write.h>
#include <stb_image.h>
#include <stb_image_resize2.h>
#include <stb_sprintf.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

struct MemBuf { unsigned char data[4096]; int len; };
static void png_cb(void *ctx, void *data, int size) {
    struct MemBuf *b = (struct MemBuf *)ctx;
    assert(b->len + size <= (int)sizeof(b->data));
    memcpy(b->data + b->len, data, (size_t)size);
    b->len += size;
}

int main(void) {
    /* 1. Encode a 4x4 RGBA image to PNG in memory with stb_image_write. */
    unsigned char src[4 * 4 * 4];
    for (int i = 0; i < (int)sizeof(src); ++i) src[i] = (unsigned char)((i % 4 == 3) ? 255 : 200);
    struct MemBuf png = { { 0 }, 0 };
    assert(stbi_write_png_to_func(png_cb, &png, 4, 4, 4, src, 4 * 4) == 1);

    /* 2. Decode the PNG back with stb_image. */
    int w = 0, h = 0, c = 0;
    unsigned char *dec = stbi_load_from_memory(png.data, png.len, &w, &h, &c, 4);
    assert(dec != NULL && w == 4 && h == 4 && memcmp(dec, src, sizeof(src)) == 0);

    /* 3. Upscale 4x4 -> 8x8 with stb_image_resize2. */
    unsigned char big[8 * 8 * 4] = { 0 };
    assert(stbir_resize_uint8_linear(dec, 4, 4, 0, big, 8, 8, 0, STBIR_RGBA) != NULL);
    assert(big[0] == 200 && big[3] == 255);
    stbi_image_free(dec);

    /* 4. Format summary with stb_sprintf. */
    char msg[128];
    stbsp_snprintf(msg, sizeof(msg), "stb pipeline OK: 4x4 -> %d PNG bytes -> 8x8 RGBA", png.len);
    puts(msg);
    return 0;
}
