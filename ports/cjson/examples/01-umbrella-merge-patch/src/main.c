#include <assert.h>
#include <cjson/cJSON.h>
#include <cjson/cJSON_Utils.h>
#include <stdio.h>
#include <stdlib.h>
int main(void) {
    cJSON *t = cJSON_Parse("{"x":1,"y":2}");
    cJSON *p = cJSON_Parse("{"y":99,"z":3}");
    cJSON *m = cJSONUtils_MergePatch(t, p);
    char *s = cJSON_PrintUnformatted(m);
    printf("cjson umbrella merge: %s\n", s);
    free(s); cJSON_Delete(m); cJSON_Delete(p);
    return 0;
}
