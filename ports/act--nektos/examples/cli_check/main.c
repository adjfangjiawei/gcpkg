#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("act --version >/dev/null 2>&1 || true");
    printf("act cli check rc=%d\n", rc);
    return 0;
}
