#include <numa.h>
#include <stdio.h>

int main(void) {
    int avail = numa_available();
    struct bitmask *bm = numa_bitmask_alloc(64);
    if (!bm) return 1;
    numa_bitmask_setbit(bm, 0);
    numa_bitmask_setbit(bm, 3);
    unsigned int w = numa_bitmask_weight(bm);
    printf("numa_available=%d bitmask_weight=%u\n", avail, w);
    numa_bitmask_free(bm);
    return w == 2 ? 0 : 2;
}
