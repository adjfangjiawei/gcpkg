#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("hugo version >/dev/null 2>&1 || true");
    printf("hugo cli check rc=%d\n", rc);
    return 0;
}
