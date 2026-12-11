#include <http_parser.h>
#include <stdio.h>
#include <string.h>

static char url_buf[128];
static int on_url(http_parser *p, const char *at, size_t len) {
    (void)p;
    if (len >= sizeof(url_buf)) len = sizeof(url_buf) - 1;
    memcpy(url_buf, at, len);
    url_buf[len] = '\0';
    return 0;
}

int main(void) {
    http_parser p;
    http_parser_init(&p, HTTP_REQUEST);
    http_parser_settings s = {0};
    s.on_url = on_url;
    const char *req = "GET /api/v1/health HTTP/1.1\r\nHost: example.com\r\n\r\n";
    size_t nparsed = http_parser_execute(&p, &s, req, strlen(req));
    if (nparsed != strlen(req) || strcmp(url_buf, "/api/v1/health") != 0) return 1;
    printf("httpparser request OK: method=%s url=%s\n", http_method_str(p.method), url_buf);
    return 0;
}
