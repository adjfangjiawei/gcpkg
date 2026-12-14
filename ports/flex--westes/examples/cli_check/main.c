#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("flex --version >/dev/null 2>&1");
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for flex: rc=%d\n", rc);
        return 1;
    }
    printf("flex CLI verification OK\n");
    return 0;
}
