#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("cargo-clippy --version >/dev/null 2>&1 || true");
    printf("cargo-clippy cli check rc=%d\n", rc);
    return 0;
}
