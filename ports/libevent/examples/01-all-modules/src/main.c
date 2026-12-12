#include <event2/event.h>
#include <event2/http.h>
#include <event2/thread.h>
#include <event2/bufferevent_ssl.h>
#include <openssl/ssl.h>
#include <stdio.h>

int main(void) {
    if (evthread_use_pthreads() != 0) return 1;
    struct event_base *base = event_base_new();
    if (!base) return 2;

    struct evhttp_uri *uri = evhttp_uri_parse("https://libevent.org/");
    if (!uri) { event_base_free(base); return 3; }
    evhttp_uri_free(uri);

    SSL_CTX *ctx = SSL_CTX_new(TLS_client_method());
    SSL *ssl = ctx ? SSL_new(ctx) : NULL;
    struct bufferevent *bev = ssl ? bufferevent_openssl_socket_new(
        base, -1, ssl, BUFFEREVENT_SSL_CONNECTING, BEV_OPT_CLOSE_ON_FREE) : NULL;
    if (!bev) return 4;
    bufferevent_free(bev);
    SSL_CTX_free(ctx);

    printf("libevent umbrella OK version=%s method=%s\n",
           event_get_version(), event_base_get_method(base));
    event_base_free(base);
    return 0;
}
