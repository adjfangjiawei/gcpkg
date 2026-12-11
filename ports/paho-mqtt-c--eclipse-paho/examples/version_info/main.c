#include <MQTTClient.h>
#include <stdio.h>

int main(void) {
    MQTTClient_nameValue *info = MQTTClient_getVersionInfo();
    if (!info) return 1;
    for (int i = 0; info[i].name != NULL; ++i) {
        printf("paho-mqtt-c %s=%s\n", info[i].name, info[i].value);
    }
    return 0;
}
