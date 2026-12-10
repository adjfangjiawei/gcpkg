#include <ft2build.h>
#include FT_FREETYPE_H
#include FT_OUTLINE_H
#include <stdio.h>

int main(void) {
    FT_Library lib = NULL;
    if (FT_Init_FreeType(&lib) != 0) return 1;
    FT_Outline outline;
    if (FT_Outline_New(lib, 3, 1, &outline) != 0) return 2;
    outline.points[0] = (FT_Vector){ 0, 0 };
    outline.points[1] = (FT_Vector){ 640, 0 };
    outline.points[2] = (FT_Vector){ 320, 640 };
    outline.tags[0] = FT_CURVE_TAG_ON;
    outline.tags[1] = FT_CURVE_TAG_ON;
    outline.tags[2] = FT_CURVE_TAG_ON;
    outline.contours[0] = 2;
    FT_BBox bbox;
    FT_Outline_Get_CBox(&outline, &bbox);
    FT_Outline_Done(lib, &outline);
    FT_Done_FreeType(lib);
    if (bbox.xMax != 640 || bbox.yMax != 640) return 3;
    printf("freetype outline CBox OK: [%ld,%ld]-[%ld,%ld]\n",
           bbox.xMin, bbox.yMin, bbox.xMax, bbox.yMax);
    return 0;
}
