#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("uv --version");
    printf("uv cli rc=%d\n", rc);
    return 0;
}
