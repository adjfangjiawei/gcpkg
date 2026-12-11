#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("hyperfine --version >/dev/null 2>&1 || true");
    printf("hyperfine cli check rc=%d\n", rc);
    return 0;
}
