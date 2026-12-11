#include <assert.h>
#include <civetweb.h>
#include <stdio.h>
int main(void) {
    assert(mg_init_library(0) != 0);
    const char *opts[] = { "listening_ports", "127.0.0.1:0", "num_threads", "1", NULL };
    struct mg_callbacks cb = {0};
    struct mg_context *ctx = mg_start(&cb, NULL, opts);
    assert(ctx != NULL);
    struct mg_server_port ports[4];
    int n = mg_get_server_ports(ctx, 4, ports);
    assert(n >= 1 && ports[0].port > 0);
    printf("civetweb-c listening on port %d (ver=%s)\n", ports[0].port, mg_version());
    mg_stop(ctx);
    mg_exit_library();
    return 0;
}
