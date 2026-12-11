#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("gitui --version >/dev/null 2>&1 || true");
    printf("gitui cli check rc=%d\n", rc);
    return 0;
}
