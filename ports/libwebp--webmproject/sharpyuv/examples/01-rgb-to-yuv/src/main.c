#include <webp/sharpyuv/sharpyuv.h>
#include <webp/sharpyuv/sharpyuv_csp.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    unsigned char rgb[16 * 16 * 3];
    memset(rgb, 128, sizeof(rgb));
    unsigned char y[16 * 16], u[8 * 8], v[8 * 8];
    const SharpYuvConversionMatrix *m = SharpYuvGetConversionMatrix(kSharpYuvMatrixWebp);
    SharpYuvOptions opts;
    if (!m || !SharpYuvOptionsInit(m, &opts)) return 1;
    int ok = SharpYuvConvertWithOptions(
        rgb, rgb + 1, rgb + 2, 3, 16 * 3, 8, y, 16, u, 8, v, 8, 8, 16, 16, &opts);
    printf("sharpyuv ver=0x%x ok=%d y0=%u\n", SharpYuvGetVersion(), ok, y[0]);
    return ok ? 0 : 2;
}
