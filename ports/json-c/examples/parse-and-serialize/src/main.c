#include <json-c/json.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    json_object *obj = json_object_new_object();
    json_object_object_add(obj, "pkg", json_object_new_string("json-c"));
    json_object_object_add(obj, "count", json_object_new_int(7));
    const char *txt = json_object_to_json_string(obj);
    json_object *parsed = json_tokener_parse(txt);
    json_object *cnt = NULL;
    int ok = parsed && json_object_object_get_ex(parsed, "count", &cnt) && json_object_get_int(cnt) == 7;
    printf("json-c OK: %s\n", txt);
    json_object_put(parsed);
    json_object_put(obj);
    return ok ? 0 : 1;
}
