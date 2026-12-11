#define CGLTF_IMPLEMENTATION
#define CGLTF_WRITE_IMPLEMENTATION
#include <assert.h>
#include <cgltf.h>
#include <cgltf_write.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    cgltf_data data = {0};
    data.asset.version = "2.0";
    data.asset.generator = "gcpkg";
    cgltf_options opt = {0};
    char buf[512];
    cgltf_size n = cgltf_write(&opt, buf, sizeof(buf), &data);
    assert(n > 0 && strstr(buf, "gcpkg") != NULL);
    printf("cgltf_write (%zu B): %s\n", (size_t)n, buf);
    return 0;
}
