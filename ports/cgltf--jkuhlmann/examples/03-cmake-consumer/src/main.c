#define CGLTF_IMPLEMENTATION
#include <cgltf.h>
#include <stdio.h>
#include <string.h>
int main(void) {
    const char *j = "{"asset":{"version":"2.0"}}";
    cgltf_options o = {0}; cgltf_data *d = NULL;
    if (cgltf_parse(&o, j, strlen(j), &d) == cgltf_result_success) {
        printf("CMake cgltf asset=%s\n", d->asset.version);
        cgltf_free(d);
    }
    return 0;
}
