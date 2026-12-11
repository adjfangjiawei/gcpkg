#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("yasm --version");
    printf("yasm --version rc=%d\n", rc);
    return rc == 0 ? 0 : 1;
}
