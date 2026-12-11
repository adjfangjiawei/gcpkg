#include <cmark.h>
#include <stdio.h>
#include <string.h>
int main(void) {
    cmark_node *doc = cmark_parse_document("*hello*", 7, CMARK_OPT_DEFAULT);
    printf("CMake libcmark ver=%s root_type=%s\n", cmark_version_string(), cmark_node_get_type_string(doc));
    cmark_node_free(doc);
    return 0;
}
