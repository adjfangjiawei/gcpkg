#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("autoconf --version >/dev/null 2>&1");
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for autoconf: rc=%d\n", rc);
        return 1;
    }
    printf("autoconf CLI verification OK\n");
    return 0;
}
