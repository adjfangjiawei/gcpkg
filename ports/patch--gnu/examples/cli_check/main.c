#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("patch --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("patch --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for patch: rc=%d\n", rc);
        return 1;
    }
    printf("patch CLI verification OK\n");
    return 0;
}
