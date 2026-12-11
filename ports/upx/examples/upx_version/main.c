#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("upx --version");
    printf("upx cli rc=%d\n", rc);
    return 0;
}
