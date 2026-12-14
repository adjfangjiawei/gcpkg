#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("gum --version >/dev/null 2>&1");
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for gum: rc=%d\n", rc);
        return 1;
    }
    printf("gum CLI verification OK\n");
    return 0;
}
