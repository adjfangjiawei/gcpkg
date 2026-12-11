#define STB_RECT_PACK_IMPLEMENTATION
#include <stb_rect_pack.h>
#include <stdio.h>

int main(void) {
    stbrp_context ctx;
    stbrp_node nodes[64];
    stbrp_init_target(&ctx, 64, 64, nodes, 64);
    stbrp_rect rects[2] = {{1, 16, 16, 0, 0, 0}, {2, 24, 16, 0, 0, 0}};
    int all = stbrp_pack_rects(&ctx, rects, 2);
    printf("stb-rect-pack all=%d r0=(%d,%d) r1=(%d,%d)\n",
           all, rects[0].x, rects[0].y, rects[1].x, rects[1].y);
    return all == 1 ? 0 : 1;
}
