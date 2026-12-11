#include <sokol_gfx.h>
#include <stdio.h>

int main(void) {
    sg_buffer_desc d = {0};
    d.size = 1024;
    d.label = "vertices";
    printf("sokol-gfx buffer size=%zu label=%s\n", d.size, d.label);
    return d.size == 1024 ? 0 : 1;
}
