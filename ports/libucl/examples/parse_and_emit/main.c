#include <ucl.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *doc = "name = \"gcpkg\"; workers = 8;";
    struct ucl_parser *p = ucl_parser_new(0);
    if (!ucl_parser_add_string(p, doc, 0)) return 1;
    ucl_object_t *root = ucl_parser_get_object(p);
    const ucl_object_t *w = ucl_object_lookup(root, "workers");
    int64_t val = ucl_object_toint(w);
    printf("libucl workers=%lld\n", (long long)val);
    ucl_object_unref(root);
    ucl_parser_free(p);
    return val == 8 ? 0 : 2;
}
