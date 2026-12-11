#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("zopfli -h >/dev/null 2>&1 || true");
    printf("zopfli-cli check rc=%d\n", rc);
    return 0;
}
