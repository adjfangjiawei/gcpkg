#include <ikcp.h>
#include <stdio.h>
#include <string.h>

typedef struct { ikcpcb *peer; } Link;
static int send_to_peer(const char *buf, int len, ikcpcb *kcp, void *user) {
    (void)kcp;
    Link *l = (Link *)user;
    ikcp_input(l->peer, buf, len);
    return 0;
}

int main(void) {
    Link l1 = {0}, l2 = {0};
    ikcpcb *k1 = ikcp_create(0x11223344, &l1);
    ikcpcb *k2 = ikcp_create(0x11223344, &l2);
    l1.peer = k2; l2.peer = k1;
    ikcp_setoutput(k1, send_to_peer);
    ikcp_setoutput(k2, send_to_peer);
    ikcp_nodelay(k1, 1, 10, 2, 1);
    ikcp_nodelay(k2, 1, 10, 2, 1);

    const char *msg = "hello-kcp";
    ikcp_send(k1, msg, (int)strlen(msg));
    for (IUINT32 t = 0; t < 200; t += 10) {
        ikcp_update(k1, t);
        ikcp_update(k2, t);
    }
    char buf[64] = {0};
    int n = ikcp_recv(k2, buf, sizeof(buf) - 1);
    ikcp_release(k1);
    ikcp_release(k2);
    if (n != (int)strlen(msg) || strcmp(buf, msg) != 0) return 1;
    printf("kcp loopback ARQ OK: received '%s'\n", buf);
    return 0;
}
