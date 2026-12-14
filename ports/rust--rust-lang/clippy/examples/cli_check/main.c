#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("cargo-clippy --version >/dev/null 2>&1");
    if (rc != 0) {
        fprintf(stderr, "CLI check failed for cargo-clippy: rc=%d\n", rc);
        return 1;
    }
    printf("cargo-clippy CLI verification OK\n");
    return 0;
}
