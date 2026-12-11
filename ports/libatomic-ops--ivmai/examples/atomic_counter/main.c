#include <atomic_ops.h>
#include <stdio.h>

int main(void) {
    AO_t v = 10;
    AO_t prev = AO_fetch_and_add1(&v);
    int swapped = AO_compare_and_swap_full(&v, 11, 42);
    printf("prev=%lu now=%lu swapped=%d\n", (unsigned long)prev, (unsigned long)AO_load_acquire(&v), swapped);
    return (prev == 10 && v == 42 && swapped == 1) ? 0 : 1;
}
