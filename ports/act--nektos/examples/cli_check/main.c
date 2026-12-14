#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("act --version >/dev/null 2>&1");
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for act: rc=%d\n", rc);
        return 1;
    }
    printf("act CLI verification OK\n");
    return 0;
}
