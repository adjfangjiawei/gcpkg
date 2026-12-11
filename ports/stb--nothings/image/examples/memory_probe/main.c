#define STB_IMAGE_IMPLEMENTATION
#include <stb_image.h>
#include <stdio.h>

int main(void) {
    unsigned char bad[8] = {0};
    int w = 0, h = 0, c = 0;
    int ok = stbi_info_from_memory(bad, sizeof(bad), &w, &h, &c);
    printf("stb-image probe bad_data=%d reason=%s\n", ok, stbi_failure_reason());
    return ok == 0 ? 0 : 1;
}
