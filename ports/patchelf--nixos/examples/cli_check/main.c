#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("patchelf --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("patchelf --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for patchelf: rc=%d\n", rc);
        return 1;
    }
    printf("patchelf CLI verification OK\n");
    return 0;
}
