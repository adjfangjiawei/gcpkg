#define SOKOL_IMPL
#include <sokol_fetch.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    sfetch_desc_t d = { 0 };
    d.max_requests = 8;
    d.num_channels = 2;
    d.num_lanes = 1;
    sfetch_setup(&d);
    assert(sfetch_valid());
    assert(sfetch_desc().max_requests == 8);
    printf("sokol_fetch setup/shutdown verified (max_requests=%u)\n", sfetch_desc().max_requests);
    sfetch_shutdown();
    return 0;
}
