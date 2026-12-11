#include <i2c/smbus.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    __s32 r = i2c_smbus_read_byte(-1);
    if (r >= 0) return 1;
    if (system("i2cdetect -V >/dev/null") != 0) return 2;
    printf("i2c-tools umbrella OK: libi2c + i2cdetect ready\n");
    return 0;
}
