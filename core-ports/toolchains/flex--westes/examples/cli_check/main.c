#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("flex --version >/dev/null 2>&1 || true");
    printf("flex cli check rc=%d\n", rc);
    return 0;
}
