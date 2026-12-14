#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("perl --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("perl --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for perl: rc=%d\n", rc);
        return 1;
    }
    printf("perl CLI verification OK\n");
    return 0;
}
