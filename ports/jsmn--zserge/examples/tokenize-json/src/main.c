#include <jsmn.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static int jsoneq(const char *json, const jsmntok_t *tok, const char *s) {
    return tok->type == JSMN_STRING &&
           (int)strlen(s) == tok->end - tok->start &&
           strncmp(json + tok->start, s, (size_t)(tok->end - tok->start)) == 0;
}

int main(void) {
    const char *js =
        "{\"pkg\":\"jsmn\",\"ring\":0,\"tags\":[\"c11\",\"zero-alloc\",\"json\"]}";
    jsmn_parser p;
    jsmntok_t t[32];
    jsmn_init(&p);

    int r = jsmn_parse(&p, js, strlen(js), t, 32);
    assert(r > 0 && t[0].type == JSMN_OBJECT);

    int saw_pkg = 0, saw_ring = 0, tag_count = 0;
    for (int i = 1; i < r; i++) {
        if (jsoneq(js, &t[i], "pkg")) {
            const jsmntok_t *v = &t[i + 1];
            assert(v->type == JSMN_STRING);
            assert(strncmp(js + v->start, "jsmn", (size_t)(v->end - v->start)) == 0);
            saw_pkg = 1;
            i++;
        } else if (jsoneq(js, &t[i], "ring")) {
            const jsmntok_t *v = &t[i + 1];
            assert(v->type == JSMN_PRIMITIVE && js[v->start] == '0');
            saw_ring = 1;
            i++;
        } else if (jsoneq(js, &t[i], "tags")) {
            const jsmntok_t *arr = &t[i + 1];
            assert(arr->type == JSMN_ARRAY && arr->size == 3);
            tag_count = arr->size;
            i += 1 + arr->size;
        }
    }
    assert(saw_pkg && saw_ring && tag_count == 3);
    printf("jsmn parsed %d tokens (pkg=jsmn ring=0 tags=%d)\n", r, tag_count);
    return 0;
}
