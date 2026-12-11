#include <lmdb.h>
#include <stdio.h>

int main(void) {
    int maj = 0, min = 0, pat = 0;
    const char *v = mdb_version(&maj, &min, &pat);
    printf("lmdb umbrella %s (%d.%d.%d)\n", v, maj, min, pat);
    return pat >= 31 ? 0 : 1;
}
