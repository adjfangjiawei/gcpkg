#include <jemalloc/jemalloc.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *ver = NULL;
    size_t sz = sizeof(ver);
    if (mallctl("version", &ver, &sz, NULL, 0) != 0 || !ver) return 1;
    void *p = malloc(4096);
    if (!p) return 2;
    memset(p, 0xAB, 4096);
    size_t usable = malloc_usable_size(p);
    free(p);
    if (usable < 4096) return 3;
    printf("jemalloc OK: version=%s usable=%zu\n", ver, usable);
    return 0;
}
