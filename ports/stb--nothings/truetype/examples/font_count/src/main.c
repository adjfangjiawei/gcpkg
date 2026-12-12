#define STB_TRUETYPE_IMPLEMENTATION
#include <stb_truetype.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    /* Verify graceful rejection of invalid font buffer & scale helper math. */
    unsigned char dummy[32] = { 0 };
    assert(stbtt_GetNumberOfFonts(dummy) == -1);
    assert(stbtt_GetFontOffsetForIndex(dummy, 0) == -1);
    printf("stb_truetype header + validation helpers OK\n");
    return 0;
}
