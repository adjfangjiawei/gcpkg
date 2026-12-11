#include <jsmn.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *js = "{\"user\": \"gcpkg\", \"ok\": true}";
    jsmn_parser p;
    jsmntok_t t[16];
    jsmn_init(&p);
    int r = jsmn_parse(&p, js, strlen(js), t, 16);
    if (r != 5 || t[0].type != JSMN_OBJECT) return 1;
    printf("jsmn tokenize OK: tokens=%d\n", r);
    return 0;
}
