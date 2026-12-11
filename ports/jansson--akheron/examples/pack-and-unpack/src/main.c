#include <jansson.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void) {
    json_t *obj = json_pack("{s:s, s:i, s:[i,i]}", "name", "gcpkg", "ver", 2, "nums", 10, 20);
    char *s = json_dumps(obj, JSON_COMPACT);
    json_error_t err;
    json_t *parsed = json_loads(s, 0, &err);
    const char *name = NULL;
    int ver = 0;
    int rc = json_unpack(parsed, "{s:s, s:i}", "name", &name, "ver", &ver);
    int ok = (rc == 0 && strcmp(name, "gcpkg") == 0 && ver == 2);
    printf("jansson OK: %s\n", s);
    free(s);
    json_decref(parsed);
    json_decref(obj);
    return ok ? 0 : 1;
}
