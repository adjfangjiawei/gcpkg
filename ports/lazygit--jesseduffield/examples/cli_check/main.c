#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("lazygit --version >/dev/null 2>&1 || true");
    printf("lazygit cli check rc=%d\n", rc);
    return 0;
}
