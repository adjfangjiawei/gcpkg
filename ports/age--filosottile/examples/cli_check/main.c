#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("age --version >/dev/null 2>&1 || true");
    printf("age cli check rc=%d\n", rc);
    return 0;
}
