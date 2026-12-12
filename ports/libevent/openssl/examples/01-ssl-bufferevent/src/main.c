#include <event2/event.h>
#include <event2/bufferevent_ssl.h>
#include <openssl/ssl.h>
#include <stdio.h>

int main(void) {
    struct event_base *base = event_base_new();
    if (!base) return 1;
    SSL_CTX *ctx = SSL_CTX_new(TLS_client_method());
    if (!ctx) { event_base_free(base); return 2; }
    SSL *ssl = SSL_new(ctx);
    if (!ssl) { SSL_CTX_free(ctx); event_base_free(base); return 3; }

    struct bufferevent *bev = bufferevent_openssl_socket_new(
        base, -1, ssl, BUFFEREVENT_SSL_CONNECTING, BEV_OPT_CLOSE_ON_FREE);
    if (!bev) {
        SSL_free(ssl);
        SSL_CTX_free(ctx);
        event_base_free(base);
        return 4;
    }
    printf("libevent_openssl OK ssl_err=%lu\n", bufferevent_get_openssl_error(bev));
    bufferevent_free(bev);
    SSL_CTX_free(ctx);
    event_base_free(base);
    return 0;
}
