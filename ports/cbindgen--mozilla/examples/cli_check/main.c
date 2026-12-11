#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("cbindgen --version >/dev/null 2>&1 || true");
    printf("cbindgen cli check rc=%d\n", rc);
    return 0;
}
