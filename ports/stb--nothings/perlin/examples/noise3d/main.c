#define STB_PERLIN_IMPLEMENTATION
#include <stb_perlin.h>
#include <stdio.h>

int main(void) {
    float n = stb_perlin_noise3(0.25f, 0.5f, 0.75f, 0, 0, 0);
    printf("stb-perlin noise3=%.6f\n", n);
    return (n >= -2.0f && n <= 2.0f) ? 0 : 1;
}
