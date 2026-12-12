#include <sokol_app.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    sapp_desc desc = { 0 };
    desc.width = 1280;
    desc.height = 720;
    desc.sample_count = 4;
    desc.window_title = "sokol-app demo";
    assert(desc.width == 1280 && desc.height == 720 && desc.sample_count == 4);
    assert(strcmp(desc.window_title, "sokol-app demo") == 0);
    printf("sokol_app descriptor verified: %dx%d MSAA=%d (%s)\n",
           desc.width, desc.height, desc.sample_count, desc.window_title);
    return 0;
}
