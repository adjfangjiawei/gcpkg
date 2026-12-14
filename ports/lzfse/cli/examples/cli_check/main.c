#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("lzfse --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("lzfse --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for lzfse: rc=%d\n", rc);
        return 1;
    }
    printf("lzfse CLI verification OK\n");
    return 0;
}
