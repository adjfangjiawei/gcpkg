#define STB_TRUETYPE_IMPLEMENTATION
#include <stb_truetype.h>
#include <stdio.h>

int main(void) {
    unsigned char dummy[16] = {0};
    int n = stbtt_GetNumberOfFonts(dummy);
    printf("stb-truetype dummy_fonts=%d\n", n);
    return n == -1 ? 0 : 1;
}
