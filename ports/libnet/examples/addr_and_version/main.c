#include <libnet.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *ver = libnet_version();
    int len = 0;
    uint8_t *mac = libnet_hex_aton("00:11:22:33:44:55", &len);
    printf("libnet %s mac_len=%d\n", ver, len);
    int ok = (ver != NULL && mac != NULL && len == 6 && mac[5] == 0x55);
    free(mac);
    return ok ? 0 : 1;
}
