#include <modbus/modbus.h>
#include <stdio.h>
#include <math.h>

int main(void) {
    modbus_t *ctx = modbus_new_tcp("127.0.0.1", 1502);
    if (!ctx) return 1;
    modbus_set_slave(ctx, 1);
    uint16_t regs[2] = {0};
    modbus_set_float_abcd(3.5f, regs);
    float back = modbus_get_float_abcd(regs);
    printf("libmodbus %s float=%.2f\n", LIBMODBUS_VERSION_STRING, back);
    modbus_free(ctx);
    return fabsf(back - 3.5f) < 1e-5f ? 0 : 2;
}
