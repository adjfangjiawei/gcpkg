#include <http_parser.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *url = "https://example.org:8443/pkg?id=7";
    struct http_parser_url u;
    http_parser_url_init(&u);
    if (http_parser_parse_url(url, strlen(url), 0, &u) != 0) return 1;
    if (u.port != 8443) return 2;
    printf("httpparser URL OK: port=%u host=%.*s\n",
           u.port, u.field_data[UF_HOST].len, url + u.field_data[UF_HOST].off);
    return 0;
}
