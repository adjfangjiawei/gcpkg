#include <lcms2.h>
#include <stdio.h>

int main(void) {
    cmsCIELab a = { 50.0, 20.0, 30.0 };
    cmsCIELab b = { 55.0, 24.0, 27.0 };
    cmsFloat64Number de76 = cmsDeltaE(&a, &b);
    cmsFloat64Number de2000 = cmsCIE2000DeltaE(&a, &b, 1.0, 1.0, 1.0);
    cmsCIExyY wp = {0};
    cmsWhitePointFromTemp(&wp, 6504.0);
    printf("dE76=%.3f dE2000=%.3f D65=(%.4f,%.4f)\n", de76, de2000, wp.x, wp.y);
    return (de76 > 6.0 && de2000 > 3.0) ? 0 : 1;
}
