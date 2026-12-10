#include <magic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void) {
    magic_t m = magic_open(MAGIC_MIME_TYPE);
    if (!m || magic_load(m, NULL) != 0) return 1;
    const char *json = "{\"gcpkg\": true}";
    const char *desc = magic_buffer(m, json, strlen(json));
    if (!desc) return 2;
    magic_close(m);
    if (system("file --version >/dev/null") != 0) return 3;
    printf("file umbrella OK: libmagic=%s + file CLI ready\n", desc);
    return 0;
}
