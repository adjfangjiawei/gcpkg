#include <mimalloc.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    char *p = (char *)mi_malloc(128);
    if (!p) return 1;
    strcpy(p, "mimalloc-ok");
    size_t usable = mi_usable_size(p);
    printf("mimalloc v%d usable=%zu str=%s\n", mi_version(), usable, p);
    mi_free(p);
    return usable >= 128 ? 0 : 2;
}
