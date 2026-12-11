#include <lcms2.h>
#include <stdio.h>

int main(void) {
    cmsHPROFILE srgb = cmsCreate_sRGBProfile();
    cmsHPROFILE lab = cmsCreateLab4Profile(NULL);
    if (!srgb || !lab) return 1;
    cmsHTRANSFORM xf = cmsCreateTransform(srgb, TYPE_RGB_8, lab, TYPE_Lab_DBL, INTENT_PERCEPTUAL, 0);
    if (!xf) return 2;
    unsigned char rgb[3] = { 255, 0, 0 };
    cmsCIELab out = {0};
    cmsDoTransform(xf, rgb, &out, 1);
    printf("sRGB(255,0,0) -> Lab(%.2f, %.2f, %.2f)\n", out.L, out.a, out.b);
    cmsDeleteTransform(xf);
    cmsCloseProfile(srgb);
    cmsCloseProfile(lab);
    return (out.L > 50.0 && out.a > 70.0) ? 0 : 3;
}
