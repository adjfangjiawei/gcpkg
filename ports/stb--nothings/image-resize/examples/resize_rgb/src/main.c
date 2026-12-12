#define STB_IMAGE_RESIZE_IMPLEMENTATION
#include <stb_image_resize2.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    unsigned char src[2 * 2 * 4];
    for (int i = 0; i < 16; ++i) src[i] = (unsigned char)((i % 4 == 3) ? 255 : 128);
    unsigned char dst[4 * 4 * 4] = { 0 };
    void *r = stbir_resize_uint8_linear(src, 2, 2, 0, dst, 4, 4, 0, STBIR_RGBA);
    assert(r != NULL && dst[0] == 128 && dst[3] == 255);
    printf("stb_image_resize2 upscaled 2x2 -> 4x4 RGBA OK\n");
    return 0;
}
