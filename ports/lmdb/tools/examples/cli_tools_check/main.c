#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("mdb_copy --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("mdb_copy --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for mdb_copy: rc=%d\n", rc);
        return 1;
    }
    printf("mdb_copy CLI verification OK\n");
    return 0;
}
