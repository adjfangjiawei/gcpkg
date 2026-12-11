#include <enet/enet.h>
#include <stdio.h>

int main(void) {
    if (enet_initialize() != 0) return 1;
    ENetAddress addr = {0};
    enet_address_set_host(&addr, "127.0.0.1");
    addr.port = 0; // ephemeral port
    ENetHost *server = enet_host_create(&addr, 4, 2, 0, 0);
    if (!server) { enet_deinitialize(); return 2; }
    ENetEvent ev;
    enet_host_service(server, &ev, 0);
    enet_host_destroy(server);
    enet_deinitialize();
    printf("enet loopback host create/service/destroy OK\n");
    return 0;
}
