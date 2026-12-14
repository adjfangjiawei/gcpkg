#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("node --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("node --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for node: rc=%d\n", rc);
        return 1;
    }
    printf("node CLI verification OK\n");
    return 0;
}
