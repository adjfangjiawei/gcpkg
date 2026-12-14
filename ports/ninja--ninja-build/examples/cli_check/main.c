#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("ninja --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("ninja --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for ninja: rc=%d\n", rc);
        return 1;
    }
    printf("ninja CLI verification OK\n");
    return 0;
}
