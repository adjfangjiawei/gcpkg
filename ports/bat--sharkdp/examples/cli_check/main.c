#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("bat --version >/dev/null 2>&1 || true");
    printf("bat cli check rc=%d\n", rc);
    return 0;
}
