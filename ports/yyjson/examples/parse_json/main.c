#include <yyjson.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *json = "{\"tool\":\"gcpkg\",\"answer\":42}";
    yyjson_doc *doc = yyjson_read(json, strlen(json), 0);
    if (!doc) return 1;
    yyjson_val *root = yyjson_doc_get_root(doc);
    int ans = yyjson_get_int(yyjson_obj_get(root, "answer"));
    const char *tool = yyjson_get_str(yyjson_obj_get(root, "tool"));
    printf("yyjson tool=%s answer=%d\n", tool ? tool : "", ans);
    yyjson_doc_free(doc);
    return ans == 42 ? 0 : 2;
}
