#include <simde/x86/sse2.h>
#include <stdio.h>
#include <stdint.h>

int main(void) {
    simde__m128i a = simde_mm_set_epi32(4, 3, 2, 1);
    simde__m128i b = simde_mm_set_epi32(40, 30, 20, 10);
    simde__m128i c = simde_mm_add_epi32(a, b);
    int32_t out[4];
    simde_mm_storeu_si128((simde__m128i*)out, c);
    printf("simde add=%d,%d,%d,%d\n", out[0], out[1], out[2], out[3]);
    return (out[0] == 11 && out[3] == 44) ? 0 : 1;
}
