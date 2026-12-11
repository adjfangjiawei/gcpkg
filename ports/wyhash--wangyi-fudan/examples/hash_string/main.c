#include <wyhash.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *s = "gcpkg-wyhash";
    uint64_t h = wyhash(s, strlen(s), 0, _wyp);
    printf("wyhash=%016llx\n", (unsigned long long)h);
    return h != 0 ? 0 : 1;
}
