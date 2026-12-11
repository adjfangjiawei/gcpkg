#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("eza --version >/dev/null 2>&1 || true");
    printf("eza cli check rc=%d\n", rc);
    return 0;
}
