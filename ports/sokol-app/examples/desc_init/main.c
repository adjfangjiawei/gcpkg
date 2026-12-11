#include <sokol_app.h>
#include <stdio.h>

int main(void) {
    sapp_desc desc = {0};
    desc.width = 800;
    desc.height = 600;
    desc.window_title = "sokol-app demo";
    printf("sokol-app desc %dx%d title=%s\n", desc.width, desc.height, desc.window_title);
    return desc.width == 800 ? 0 : 1;
}
