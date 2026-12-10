#include <ft2build.h>
#include FT_FREETYPE_H
#include <stdio.h>

int main(void) {
    FT_Library lib = NULL;
    if (FT_Init_FreeType(&lib) != 0) return 1;
    FT_Int maj = 0, min = 0, pat = 0;
    FT_Library_Version(lib, &maj, &min, &pat);
    FT_Vector v = { 100 << 6, 0 };
    FT_Matrix mat = { 0, -(1 << 16), (1 << 16), 0 };
    FT_Vector_Transform(&v, &mat);
    FT_Done_FreeType(lib);
    if (v.x != 0 || v.y != (100 << 6)) return 2;
    printf("freetype OK: version=%d.%d.%d rotated=(%ld,%ld)\n", maj, min, pat, v.x, v.y);
    return 0;
}
