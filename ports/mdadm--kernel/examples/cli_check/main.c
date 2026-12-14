#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("mdadm --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("mdadm --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for mdadm: rc=%d\n", rc);
        return 1;
    }
    printf("mdadm CLI verification OK\n");
    return 0;
}
