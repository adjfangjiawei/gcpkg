#include <skcms.h>
#include <stdio.h>

int main(void) {
    const skcms_ICCProfile* srgb = skcms_sRGB_profile();
    const skcms_ICCProfile* xyz = skcms_XYZD50_profile();
    unsigned char src[4] = {255, 128, 64, 255};
    float dst[4] = {0};
    bool ok = skcms_Transform(src, skcms_PixelFormat_RGBA_8888, skcms_AlphaFormat_Unpremul, srgb,
                              dst, skcms_PixelFormat_RGBA_ffff, skcms_AlphaFormat_Unpremul, xyz, 1);
    printf("skcms transform ok=%d X=%.3f Y=%.3f Z=%.3f\n", ok ? 1 : 0, dst[0], dst[1], dst[2]);
    return ok ? 0 : 1;
}
