#include <parson.h>
#include <parson.c>
#include <stdio.h>
#include <string.h>

int main(void) {
    JSON_Value *v = json_parse_string("{\"tool\":\"gcpkg\",\"ok\":true}");
    if (!v) return 1;
    JSON_Object *o = json_value_get_object(v);
    const char *tool = json_object_get_string(o, "tool");
    int ok = json_object_get_boolean(o, "ok");
    printf("parson tool=%s ok=%d\n", tool, ok);
    int res = (tool && strcmp(tool, "gcpkg") == 0 && ok == 1);
    json_value_free(v);
    return res ? 0 : 2;
}
