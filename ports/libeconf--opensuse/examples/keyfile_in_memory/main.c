#include <libeconf.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void) {
    econf_file *kf = NULL;
    if (econf_newKeyFile(&kf, '=', '#') != ECONF_SUCCESS) return 1;
    if (econf_setStringValue(kf, "server", "name", "gcpkg") != ECONF_SUCCESS) return 2;
    if (econf_setIntValue(kf, "server", "port", 9000) != ECONF_SUCCESS) return 3;
    char *val = NULL;
    int32_t port = 0;
    econf_getStringValue(kf, "server", "name", &val);
    econf_getIntValue(kf, "server", "port", &port);
    printf("name=%s port=%d\n", val ? val : "?", (int)port);
    int ok = (val && strcmp(val, "gcpkg") == 0 && port == 9000);
    free(val);
    econf_free(kf);
    return ok ? 0 : 4;
}
