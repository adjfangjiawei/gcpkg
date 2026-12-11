#include <zmq.h>
#include <cstdio>
#include <cstring>

int main() {
    int maj, min, pat;
    zmq_version(&maj, &min, &pat);
    void *ctx = zmq_ctx_new();
    void *a = zmq_socket(ctx, ZMQ_PAIR);
    void *b = zmq_socket(ctx, ZMQ_PAIR);
    if (zmq_bind(a, "inproc://gcpkg_ex") != 0) return 1;
    if (zmq_connect(b, "inproc://gcpkg_ex") != 0) return 2;
    zmq_send(b, "ping", 4, 0);
    char buf[16] = {0};
    int n = zmq_recv(a, buf, sizeof(buf), 0);
    std::printf("libzmq %d.%d.%d recv=%s\n", maj, min, pat, buf);
    zmq_close(b);
    zmq_close(a);
    zmq_ctx_term(ctx);
    return (n == 4 && std::strcmp(buf, "ping") == 0) ? 0 : 3;
}
