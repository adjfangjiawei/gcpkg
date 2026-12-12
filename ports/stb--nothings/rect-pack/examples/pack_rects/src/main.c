#define STB_RECT_PACK_IMPLEMENTATION
#include <stb_rect_pack.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    stbrp_context ctx;
    stbrp_node nodes[64];
    stbrp_init_target(&ctx, 64, 64, nodes, 64);
    stbrp_rect rects[3] = {
        { 1, 16, 16, 0, 0, 0 },
        { 2, 24, 16, 0, 0, 0 },
        { 3, 20, 20, 0, 0, 0 },
    };
    assert(stbrp_pack_rects(&ctx, rects, 3) == 1);
    for (int i = 0; i < 3; ++i) assert(rects[i].was_packed == 1);
    printf("stb_rect_pack packed 3 rects into 64x64 atlas OK\n");
    return 0;
}
