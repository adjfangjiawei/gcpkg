#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("pkgconf --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("pkgconf --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for pkgconf: rc=%d\n", rc);
        return 1;
    }
    printf("pkgconf CLI verification OK\n");
    return 0;
}
