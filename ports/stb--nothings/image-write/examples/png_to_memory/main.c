#define STB_IMAGE_WRITE_IMPLEMENTATION
#include <stb_image_write.h>
#include <stdio.h>

static void count_cb(void* ctx, void* data, int size) {
    (void)data;
    *(int*)ctx += size;
}

int main(void) {
    unsigned char px[4 * 4 * 3] = {0};
    int total = 0;
    int ok = stbi_write_png_to_func(count_cb, &total, 4, 4, 3, px, 4 * 3);
    printf("stb-image-write ok=%d png_bytes=%d\n", ok, total);
    return (ok && total > 16) ? 0 : 1;
}
