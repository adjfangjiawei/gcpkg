#include <assert.h>
#include <cjson/cJSON.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
int main(void) {
    cJSON *root = cJSON_CreateObject();
    cJSON_AddStringToObject(root, "pkg", "gcpkg");
    cJSON_AddNumberToObject(root, "count", 1249);
    char *printed = cJSON_PrintUnformatted(root);
    cJSON *parsed = cJSON_Parse(printed);
    assert(strcmp(cJSON_GetObjectItem(parsed, "pkg")->valuestring, "gcpkg") == 0);
    printf("cjson-core: %s\n", printed);
    free(printed);
    cJSON_Delete(parsed);
    cJSON_Delete(root);
    return 0;
}
