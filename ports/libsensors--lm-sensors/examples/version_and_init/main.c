#include <sensors/sensors.h>
#include <stdio.h>

int main(void) {
    printf("libsensors version=%s\n", libsensors_version);
    int rc = sensors_init(NULL);
    if (rc == 0) sensors_cleanup();
    return libsensors_version != NULL ? 0 : 1;
}
