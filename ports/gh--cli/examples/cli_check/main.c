#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("gh --version >/dev/null 2>&1");
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for gh: rc=%d\n", rc);
        return 1;
    }
    printf("gh CLI verification OK\n");
    return 0;
}
