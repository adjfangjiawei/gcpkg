#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("nasm --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("nasm --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for nasm: rc=%d\n", rc);
        return 1;
    }
    printf("nasm CLI verification OK\n");
    return 0;
}
