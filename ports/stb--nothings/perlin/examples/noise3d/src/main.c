#define STB_PERLIN_IMPLEMENTATION
#include <stb_perlin.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    float n1 = stb_perlin_noise3(0.25f, 0.5f, 0.75f, 0, 0, 0);
    float n2 = stb_perlin_noise3(0.25f, 0.5f, 0.75f, 0, 0, 0);
    float fbm = stb_perlin_fbm_noise3(1.2f, 2.3f, 3.4f, 2.0f, 0.5f, 4);
    assert(n1 == n2 && n1 >= -2.0f && n1 <= 2.0f);
    assert(fbm >= -4.0f && fbm <= 4.0f);
    printf("stb_perlin noise3=%.6f fbm=%.6f OK\n", n1, fbm);
    return 0;
}
