#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("bison --version >/dev/null 2>&1 || true");
    printf("bison cli check rc=%d\n", rc);
    return 0;
}
