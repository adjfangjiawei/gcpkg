#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("rustc --version");
    printf("rustc-bin rc=%d\n", rc);
    return 0;
}
