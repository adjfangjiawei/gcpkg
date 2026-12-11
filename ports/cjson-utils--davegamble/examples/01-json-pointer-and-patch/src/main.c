#include <assert.h>
#include <cjson/cJSON.h>
#include <cjson/cJSON_Utils.h>
#include <stdio.h>
#include <stdlib.h>
int main(void) {
    cJSON *doc = cJSON_Parse("{"a":{"b":1}}");
    cJSON *val = cJSONUtils_GetPointer(doc, "/a/b");
    assert(val && val->valueint == 1);
    cJSON *patch = cJSON_Parse("[{"op":"replace","path":"/a/b","value":42}]");
    assert(cJSONUtils_ApplyPatches(doc, patch) == 0);
    assert(cJSONUtils_GetPointer(doc, "/a/b")->valueint == 42);
    char *s = cJSON_PrintUnformatted(doc);
    printf("cjson-utils patched: %s\n", s);
    free(s); cJSON_Delete(patch); cJSON_Delete(doc);
    return 0;
}
