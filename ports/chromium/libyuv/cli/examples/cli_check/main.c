#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("yuvconvert --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("yuvconvert --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for yuvconvert: rc=%d\n", rc);
        return 1;
    }
    printf("yuvconvert CLI verification OK\n");
    return 0;
}
