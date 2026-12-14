#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("lua --version >/dev/null 2>&1");
    if (rc != 0) {
        rc = system("lua --help >/dev/null 2>&1");
    }
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for lua: rc=%d\n", rc);
        return 1;
    }
    printf("lua CLI verification OK\n");
    return 0;
}
