#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("ruff --version");
    printf("ruff cli rc=%d\n", rc);
    return 0;
}
