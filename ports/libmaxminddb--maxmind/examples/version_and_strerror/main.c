#include <maxminddb.h>
#include <stdio.h>

int main(void) {
    const char *v = MMDB_lib_version();
    const char *e = MMDB_strerror(MMDB_FILE_OPEN_ERROR);
    printf("libmaxminddb %s err=%s\n", v, e);
    return (v && e) ? 0 : 1;
}
