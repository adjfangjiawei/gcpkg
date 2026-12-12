#define STB_IMAGE_WRITE_IMPLEMENTATION
#include <stb_image_write.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

struct Buf { unsigned char data[2048]; int len; };
static void write_cb(void *ctx, void *data, int size) {
    struct Buf *b = (struct Buf *)ctx;
    if (b->len + size <= (int)sizeof(b->data)) {
        memcpy(b->data + b->len, data, (size_t)size);
        b->len += size;
    }
}

int main(void) {
    unsigned char px[4 * 4 * 3];
    for (int i = 0; i < (int)sizeof(px); ++i) px[i] = (unsigned char)(i * 5);
    struct Buf out = { { 0 }, 0 };
    int ok = stbi_write_png_to_func(write_cb, &out, 4, 4, 3, px, 4 * 3);
    assert(ok == 1 && out.len > 32);
    assert(memcmp(out.data, "\x89PNG\r\n\x1a\n", 8) == 0);
    printf("stb_image_write encoded 4x4 RGB -> %d PNG bytes OK\n", out.len);
    return 0;
}
