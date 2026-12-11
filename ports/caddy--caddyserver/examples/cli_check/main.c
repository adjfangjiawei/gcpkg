#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("caddy version >/dev/null 2>&1 || true");
    printf("caddy cli check rc=%d\n", rc);
    return 0;
}
