#include <lcms2.h>
#include <cstdio>

int main() {
    cmsHPROFILE p = cmsCreate_sRGBProfile();
    if (!p) return 1;
    std::printf("lcms2 version %d profile created\n", cmsGetEncodedCMMversion());
    cmsCloseProfile(p);
    return 0;
}
