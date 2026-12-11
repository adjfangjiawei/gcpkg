#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("dust --version >/dev/null 2>&1 || true");
    printf("dust cli check rc=%d\n", rc);
    return 0;
}
