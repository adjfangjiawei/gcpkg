#include <sensors/sensors.h>
#include <stdio.h>

int main(void) {
    printf("lm-sensors umbrella libsensors=%s\n", libsensors_version);
    return libsensors_version != NULL ? 0 : 1;
}
