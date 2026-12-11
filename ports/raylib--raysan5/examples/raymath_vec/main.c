#include <raylib.h>
#include <raymath.h>
#include <stdio.h>

int main(void) {
    Vector3 a = {1.0f, 2.0f, 3.0f};
    Vector3 b = {4.0f, 5.0f, 6.0f};
    float dot = Vector3DotProduct(a, b);
    Color c = ColorFromHSV(120.0f, 0.5f, 0.8f);
    printf("raylib dot=%.1f rgb=(%u,%u,%u)\n", dot, c.r, c.g, c.b);
    return (dot > 31.9f && dot < 32.1f) ? 0 : 1;
}
