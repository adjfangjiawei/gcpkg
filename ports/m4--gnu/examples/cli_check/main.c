#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("m4 --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("m4 --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for m4: rc=%d\n", rc);
        return 1;
    }
    printf("m4 CLI verification OK\n");
    return 0;
}
