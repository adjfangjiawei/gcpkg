#include <libpq-fe.h>
#include <stdio.h>

int main(void) {
    int ver = PQlibVersion();
    char *err = NULL;
    PQconninfoOption *opts = PQconninfoParse("host=127.0.0.1 port=5432 dbname=test", &err);
    if (!opts) { if (err) PQfreemem(err); return 1; }
    printf("libpq version=%d parsed conninfo OK\n", ver);
    PQconninfoFree(opts);
    return ver >= 170000 ? 0 : 2;
}
