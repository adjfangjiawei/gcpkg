#include <enet/enet.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    if (enet_initialize() != 0) return 1;
    const char *msg = "hello-enet";
    ENetPacket *pkt = enet_packet_create(msg, strlen(msg) + 1, ENET_PACKET_FLAG_RELIABLE);
    if (!pkt || strcmp((const char *)pkt->data, msg) != 0) return 2;
    enet_packet_destroy(pkt);
    ENetAddress addr;
    if (enet_address_set_host(&addr, "127.0.0.1") != 0) return 3;
    addr.port = 12345;
    printf("enet OK: version=%u.%u.%u host=0x%08x port=%u\n",
           ENET_VERSION_MAJOR, ENET_VERSION_MINOR, ENET_VERSION_PATCH,
           addr.host, addr.port);
    enet_deinitialize();
    return 0;
}
