#define SOKOL_IMPL
#include <sokol_fetch.h>
#include <stdio.h>

int main(void) {
    sfetch_desc_t d = {0};
    d.max_requests = 4;
    d.num_channels = 1;
    d.num_lanes = 1;
    sfetch_setup(&d);
    bool valid = sfetch_valid();
    printf("sokol-fetch valid=%d\n", valid ? 1 : 0);
    sfetch_shutdown();
    return valid ? 0 : 1;
}
