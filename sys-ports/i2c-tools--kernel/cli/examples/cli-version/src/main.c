#include <stdio.h>
#include <stdlib.h>

int main(void) {
    if (system("i2cdetect -V") != 0) return 1;
    if (system("command -v i2ctransfer >/dev/null") != 0) return 2;
    printf("i2c-tools-cli OK\n");
    return 0;
}
