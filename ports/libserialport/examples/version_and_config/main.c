#include <libserialport.h>
#include <stdio.h>

int main(void) {
    struct sp_port_config *cfg = NULL;
    if (sp_new_config(&cfg) != SP_OK) return 1;
    sp_set_config_baudrate(cfg, 115200);
    sp_set_config_bits(cfg, 8);
    int baud = 0;
    sp_get_config_baudrate(cfg, &baud);
    printf("libserialport %s baud=%d\n", sp_get_package_version_string(), baud);
    sp_free_config(cfg);
    return baud == 115200 ? 0 : 2;
}
