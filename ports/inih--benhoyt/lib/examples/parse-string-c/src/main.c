#include <ini.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { int port; char host[64]; } Cfg;
static int handler(void *user, const char *sec, const char *name, const char *val) {
    Cfg *c = (Cfg *)user;
    if (strcmp(sec, "net") == 0 && strcmp(name, "port") == 0) c->port = atoi(val);
    if (strcmp(sec, "net") == 0 && strcmp(name, "host") == 0) snprintf(c->host, sizeof(c->host), "%s", val);
    return 1;
}

int main(void) {
    const char *text = "[net]\nhost = 127.0.0.1\nport = 8080\n";
    Cfg c = {0};
    if (ini_parse_string(text, handler, &c) != 0) return 1;
    if (c.port != 8080 || strcmp(c.host, "127.0.0.1") != 0) return 2;
    printf("libinih C parse OK: %s:%d\n", c.host, c.port);
    return 0;
}
