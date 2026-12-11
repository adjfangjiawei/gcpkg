#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("buf --version >/dev/null 2>&1 || true");
    printf("buf cli check rc=%d\n", rc);
    return 0;
}
