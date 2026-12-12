#include <i2c/smbus.h>
#include <stdio.h>

int main(void) {
    /* Call with invalid fd (-1) to verify linkage without requiring hardware I2C */
    __s32 r = i2c_smbus_read_byte(-1);
    if (r >= 0) return 1;
    printf("libi2c SMBus link+error-path OK (ret=%d)\n", (int)r);
    return 0;
}
