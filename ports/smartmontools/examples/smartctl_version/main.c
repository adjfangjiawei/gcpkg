#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int rc = system("smartctl --version");
    printf("smartmontools cli rc=%d\n", rc);
    return 0;
}
