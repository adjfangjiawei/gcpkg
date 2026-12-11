#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("esbuild --version >/dev/null 2>&1 || true");
    printf("esbuild cli check rc=%d\n", rc);
    return 0;
}
