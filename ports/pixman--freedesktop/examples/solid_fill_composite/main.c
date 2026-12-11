#include <pixman.h>
#include <stdio.h>
#include <stdint.h>

int main(void) {
    uint32_t pixels[4 * 4] = {0};
    pixman_image_t *dst = pixman_image_create_bits(PIXMAN_a8r8g8b8, 4, 4, pixels, 4 * 4);
    pixman_color_t red = { 0xffff, 0, 0, 0xffff };
    pixman_image_t *src = pixman_image_create_solid_fill(&red);
    pixman_image_composite32(PIXMAN_OP_SRC, src, NULL, dst, 0, 0, 0, 0, 0, 0, 4, 4);
    printf("pixman %s pixel[0]=0x%08x\n", pixman_version_string(), pixels[0]);
    pixman_image_unref(src);
    pixman_image_unref(dst);
    return pixels[0] == 0xffff0000u ? 0 : 1;
}
