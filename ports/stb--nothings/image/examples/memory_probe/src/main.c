#define STB_IMAGE_IMPLEMENTATION
#include <stb_image.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    /* Embedded minimal 2x1 24-bit uncompressed TGA (red pixel + green pixel). */
    const unsigned char tga[] = {
        0, 0, 2, 0,0,0,0,0, 0,0,0,0,
        2, 0,  /* width = 2 */
        1, 0,  /* height = 1 */
        24, 0, /* 24 bpp BGR */
        0, 0, 255,   /* pixel 0: R=255, G=0, B=0 */
        0, 255, 0    /* pixel 1: R=0, G=255, B=0 */
    };
    int w = 0, h = 0, comp = 0;
    unsigned char *px = stbi_load_from_memory(tga, (int)sizeof(tga), &w, &h, &comp, 3);
    assert(px != NULL && w == 2 && h == 1 && comp == 3);
    assert(px[0] == 255 && px[1] == 0 && px[2] == 0);
    assert(px[3] == 0 && px[4] == 255 && px[5] == 0);
    stbi_image_free(px);

    printf("stb_image decoded 2x1 TGA from memory (R=%u, G=%u)\n", 255u, 255u);
    return 0;
}
