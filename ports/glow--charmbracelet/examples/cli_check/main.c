#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("glow --version >/dev/null 2>&1 || true");
    printf("glow cli check rc=%d\n", rc);
    return 0;
}
