#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("gh --version >/dev/null 2>&1 || true");
    printf("gh cli check rc=%d\n", rc);
    return 0;
}
