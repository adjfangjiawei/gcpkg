#include <event2/http.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    struct evhttp_uri *uri = evhttp_uri_parse("https://gcpkg.dev:8443/ports/libevent?mode=atomic");
    if (!uri) return 1;
    const char *scheme = evhttp_uri_get_scheme(uri);
    const char *host = evhttp_uri_get_host(uri);
    int port = evhttp_uri_get_port(uri);
    const char *path = evhttp_uri_get_path(uri);
    printf("libevent_extra uri=%s://%s:%d%s\n", scheme ? scheme : "", host ? host : "", port, path ? path : "");
    int ok = (scheme && strcmp(scheme, "https") == 0 &&
              host && strcmp(host, "gcpkg.dev") == 0 &&
              port == 8443 &&
              path && strcmp(path, "/ports/libevent") == 0);
    evhttp_uri_free(uri);
    return ok ? 0 : 2;
}
