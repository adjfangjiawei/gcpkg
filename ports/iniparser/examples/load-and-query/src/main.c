#include <iniparser.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    FILE *f = fopen("sample.ini", "w");
    if (!f) return 1;
    fprintf(f, "[server]\nhost = localhost\nport = 9000\ntls = true\n");
    fclose(f);
    dictionary *d = iniparser_load("sample.ini");
    remove("sample.ini");
    if (!d) return 2;
    const char *host = iniparser_getstring(d, "server:host", "");
    int port = iniparser_getint(d, "server:port", 0);
    int tls = iniparser_getboolean(d, "server:tls", 0);
    int ok = (strcmp(host, "localhost") == 0 && port == 9000 && tls == 1);
    printf("iniparser OK: %s:%d tls=%d\n", host, port, tls);
    iniparser_freedict(d);
    return ok ? 0 : 3;
}
