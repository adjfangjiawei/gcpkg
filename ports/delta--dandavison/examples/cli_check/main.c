#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("delta --version >/dev/null 2>&1 || true");
    printf("delta cli check rc=%d\n", rc);
    return 0;
}
