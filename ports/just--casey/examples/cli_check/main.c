#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("just --version >/dev/null 2>&1 || true");
    printf("just cli check rc=%d\n", rc);
    return 0;
}
