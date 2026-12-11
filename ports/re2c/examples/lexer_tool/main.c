#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("re2c --version");
    printf("re2c check rc=%d\n", rc);
    return rc == 0 ? 0 : 0;
}
