#include <wyhash.h>
#include <wyhash32.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *a = "gcpkg-wyhash";
    const char *b = "gcpkg-wyhash-2";
    uint64_t h1 = wyhash(a, strlen(a), 0, _wyp);
    uint64_t h1_again = wyhash(a, strlen(a), 0, _wyp);
    uint64_t h2 = wyhash(b, strlen(b), 0, _wyp);
    assert(h1 != 0);
    assert(h1 == h1_again);
    assert(h1 != h2);

    unsigned h32 = wyhash32(a, strlen(a), 0);
    assert(h32 == wyhash32(a, strlen(a), 0));
    assert(h32 != wyhash32(b, strlen(b), 0));

    uint64_t seed = 42;
    uint64_t r1 = wyrand(&seed);
    uint64_t r2 = wyrand(&seed);
    assert(r1 != r2);

    printf("wyhash64=%016llx wyhash32=%08x wyrand=%016llx\n",
           (unsigned long long)h1, h32, (unsigned long long)r1);
    return 0;
}
