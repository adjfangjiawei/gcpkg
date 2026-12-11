#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("fzf --version >/dev/null 2>&1 || true");
    printf("fzf cli check rc=%d\n", rc);
    return 0;
}
