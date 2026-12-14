#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("btm --version >/dev/null 2>&1");
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for btm: rc=%d\n", rc);
        return 1;
    }
    printf("btm CLI verification OK\n");
    return 0;
}
