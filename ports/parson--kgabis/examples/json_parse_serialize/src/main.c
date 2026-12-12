#include <parson.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    /* 1. Parse JSON and query nested fields via dot-notation. */
    const char *input =
        "{\"project\":{\"name\":\"gcpkg\",\"atomic\":true},\"targets\":[\"c\",\"cpp\"]}";
    JSON_Value *root = json_parse_string(input);
    assert(root != NULL);

    JSON_Object *obj = json_value_get_object(root);
    assert(strcmp(json_object_dotget_string(obj, "project.name"), "gcpkg") == 0);
    assert(json_object_dotget_boolean(obj, "project.atomic") == 1);

    JSON_Array *targets = json_object_get_array(obj, "targets");
    assert(targets != NULL && json_array_get_count(targets) == 2);
    assert(strcmp(json_array_get_string(targets, 0), "c") == 0);

    /* 2. Mutate object & append to array, then serialize and round-trip. */
    assert(json_object_dotset_number(obj, "project.version", 2.0) == JSONSuccess);
    assert(json_array_append_string(targets, "rust") == JSONSuccess);

    char *serialized = json_serialize_to_string(root);
    assert(serialized != NULL);

    JSON_Value *reparsed = json_parse_string(serialized);
    assert(reparsed != NULL);
    JSON_Object *robj = json_value_get_object(reparsed);
    assert(json_object_dotget_number(robj, "project.version") == 2.0);
    assert(json_array_get_count(json_object_get_array(robj, "targets")) == 3);

    printf("parson serialized: %s\n", serialized);
    json_free_serialized_string(serialized);
    json_value_free(reparsed);
    json_value_free(root);
    return 0;
}
