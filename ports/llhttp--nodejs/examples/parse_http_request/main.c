#include <llhttp.h>
#include <stdio.h>
#include <string.h>

static int url_cb(llhttp_t *p, const char *at, size_t len) {
    (void)p;
    printf("url=%.*s\n", (int)len, at);
    return 0;
}

int main(void) {
    llhttp_t parser;
    llhttp_settings_t settings;
    llhttp_settings_init(&settings);
    settings.on_url = url_cb;
    llhttp_init(&parser, HTTP_REQUEST, &settings);
    const char *req = "GET /status HTTP/1.1\r\nHost: localhost\r\n\r\n";
    llhttp_errno_t err = llhttp_execute(&parser, req, strlen(req));
    printf("llhttp %d.%d.%d err=%s method=%s\n",
           LLHTTP_VERSION_MAJOR, LLHTTP_VERSION_MINOR, LLHTTP_VERSION_PATCH,
           llhttp_errno_name(err), llhttp_method_name((llhttp_method_t)parser.method));
    return (err == HPE_OK && parser.method == HTTP_GET) ? 0 : 1;
}
