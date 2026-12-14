#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("numactl --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("numactl --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for numactl: rc=%d\n", rc);
        return 1;
    }
    printf("numactl CLI verification OK\n");
    return 0;
}
