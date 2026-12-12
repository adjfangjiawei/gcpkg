#define SOKOL_IMPL
#include <sokol_args.h>
#include <sokol_time.h>
#include <sokol_log.h>
#include <sokol_fetch.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    stm_setup();
    uint64_t t0 = stm_now();

    char *argv[] = { "sokol-demo", "renderer=headless", "workers=2" };
    sargs_desc ad = { 0 };
    ad.argc = 3;
    ad.argv = argv;
    sargs_setup(&ad);
    assert(strcmp(sargs_value("renderer"), "headless") == 0);

    sfetch_desc_t fd = { 0 };
    fd.max_requests = 4;
    fd.num_channels = 1;
    fd.num_lanes = 1;
    sfetch_setup(&fd);
    assert(sfetch_valid());

    slog_func("sokol", 3, 0, "multi-component pipeline active", __LINE__, __FILE__, NULL);
    double us = stm_us(stm_since(t0));
    assert(us >= 0.0);

    printf("sokol umbrella OK: renderer=%s elapsed=%.3f us\n", sargs_value("renderer"), us);
    sfetch_shutdown();
    sargs_shutdown();
    return 0;
}
