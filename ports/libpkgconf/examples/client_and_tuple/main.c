#include <libpkgconf/libpkgconf.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    pkgconf_client_t client;
    pkgconf_client_init(&client, NULL, NULL, NULL, NULL, NULL);
    pkgconf_list_t vars = PKGCONF_LIST_INITIALIZER;
    pkgconf_tuple_add(&client, &vars, "prefix", "/opt/gcpkg", false);
    const char *v = pkgconf_tuple_find(&client, &vars, "prefix");
    printf("libpkgconf prefix=%s\n", v ? v : "?");
    int ok = (v && strcmp(v, "/opt/gcpkg") == 0);
    pkgconf_tuple_free(&vars);
    pkgconf_client_deinit(&client);
    return ok ? 0 : 1;
}
