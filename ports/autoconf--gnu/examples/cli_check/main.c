#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("autoconf --version >/dev/null 2>&1 || true");
    printf("autoconf cli check rc=%d\n", rc);
    return 0;
}
