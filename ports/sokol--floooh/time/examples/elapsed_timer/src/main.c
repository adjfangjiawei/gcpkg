#define SOKOL_IMPL
#include <sokol_time.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    stm_setup();
    uint64_t t0 = stm_now();
    volatile uint64_t acc = 0;
    for (uint64_t i = 0; i < 20000; ++i) acc += i;
    uint64_t dt = stm_since(t0);
    double us = stm_us(dt);
    double ns = stm_ns(dt);
    assert(acc > 0 && us >= 0.0 && ns >= us * 999.0);
    printf("sokol_time elapsed=%.3f us (%.0f ns)\n", us, ns);
    return 0;
}
