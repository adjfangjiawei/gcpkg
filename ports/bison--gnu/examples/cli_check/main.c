#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("bison --version >/dev/null 2>&1");
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for bison: rc=%d\n", rc);
        return 1;
    }
    printf("bison CLI verification OK\n");
    return 0;
}
