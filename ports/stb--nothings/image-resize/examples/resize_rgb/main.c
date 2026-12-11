#define STB_IMAGE_RESIZE_IMPLEMENTATION
#include <stb_image_resize2.h>
#include <stdio.h>

int main(void) {
    unsigned char src[2 * 2 * 4];
    for (int i = 0; i < 16; ++i) src[i] = 128;
    unsigned char dst[4 * 4 * 4] = {0};
    void* r = stbir_resize_uint8_linear(src, 2, 2, 0, dst, 4, 4, 0, STBIR_RGBA);
    printf("stb-image-resize ok=%d dst0=%u\n", r != NULL ? 1 : 0, dst[0]);
    return (r != NULL && dst[0] == 128) ? 0 : 1;
}
