#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("sensors --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("sensors --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for sensors: rc=%d\n", rc);
        return 1;
    }
    printf("sensors CLI verification OK\n");
    return 0;
}
