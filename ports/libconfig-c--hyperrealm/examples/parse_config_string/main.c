#include <libconfig.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    config_t cfg;
    config_init(&cfg);
    const char *src = "app = { name = \"gcpkg\"; port = 8080; enabled = true; };";
    if (!config_read_string(&cfg, src)) return 1;
    const char *name = NULL;
    int port = 0, enabled = 0;
    config_lookup_string(&cfg, "app.name", &name);
    config_lookup_int(&cfg, "app.port", &port);
    config_lookup_bool(&cfg, "app.enabled", &enabled);
    printf("name=%s port=%d enabled=%d\n", name, port, enabled);
    int ok = (name && strcmp(name, "gcpkg") == 0 && port == 8080 && enabled == 1);
    config_destroy(&cfg);
    return ok ? 0 : 2;
}
