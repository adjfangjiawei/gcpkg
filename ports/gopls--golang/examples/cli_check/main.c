#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("gopls version >/dev/null 2>&1 || true");
    printf("gopls cli check rc=%d\n", rc);
    return 0;
}
