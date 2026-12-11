#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("croc --version >/dev/null 2>&1 || true");
    printf("croc cli check rc=%d\n", rc);
    return 0;
}
