#include <sokol_gfx.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    sg_buffer_desc vb = { 0 };
    vb.size = 4096;
    vb.label = "quad-vertices";
    sg_image_desc img = { 0 };
    img.width = 256;
    img.height = 256;
    img.pixel_format = SG_PIXELFORMAT_RGBA8;
    assert(vb.size == 4096 && strcmp(vb.label, "quad-vertices") == 0);
    assert(img.width == 256 && img.height == 256);
    printf("sokol_gfx descriptors verified: buf=%zu (%s), img=%dx%d\n",
           vb.size, vb.label, img.width, img.height);
    return 0;
}
