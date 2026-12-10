#define CGLTF_IMPLEMENTATION
#include <assert.h>
#include <cgltf.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *doc = "{"asset":{"version":"2.0"},"scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"name":"cube"}]}";
    cgltf_options opt = {0};
    cgltf_data *data = NULL;
    assert(cgltf_parse(&opt, doc, strlen(doc), &data) == cgltf_result_success);
    assert(data->nodes_count == 1 && strcmp(data->nodes[0].name, "cube") == 0);
    printf("cgltf parsed node=%s (version=%s)\n", data->nodes[0].name, data->asset.version);
    cgltf_free(data);
    return 0;
}
