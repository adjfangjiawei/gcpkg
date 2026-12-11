#define SOKOL_IMPL
#include <sokol_time.h>
#include <stdio.h>

int main(void) {
    stm_setup();
    uint64_t t0 = stm_now();
    volatile int acc = 0;
    for (int i = 0; i < 10000; ++i) acc += i;
    double us = stm_us(stm_since(t0));
    printf("sokol-time elapsed=%.3f us\n", us);
    return us >= 0.0 ? 0 : 1;
}
