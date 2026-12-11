#include <stdio.h>
#include <fontconfig/fontconfig.h>

int main(void) {
    int ver = FcGetVersion();
    FcPattern *pat = FcPatternCreate();
    if (!pat) {
        fprintf(stderr, "FcPatternCreate failed\n");
        return 1;
    }
    FcPatternAddString(pat, FC_FAMILY, (const FcChar8 *)"sans-serif");
    FcPatternDestroy(pat);
    printf("fontconfig version=%d\n", ver);
    return 0;
}
