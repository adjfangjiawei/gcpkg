#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("gn --version >/dev/null 2>&1");
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for gn: rc=%d\n", rc);
        return 1;
    }
    printf("gn CLI verification OK\n");
    return 0;
}
