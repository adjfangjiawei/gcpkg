#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("lazygit --version >/dev/null 2>&1");
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for lazygit: rc=%d\n", rc);
        return 1;
    }
    printf("lazygit CLI verification OK\n");
    return 0;
}
