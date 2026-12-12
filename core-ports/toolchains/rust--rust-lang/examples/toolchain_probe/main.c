#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("rustc --version");
    printf("rust toolchain rc=%d\n", rc);
    return 0;
}
