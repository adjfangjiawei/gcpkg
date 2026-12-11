#define STB_SPRINTF_IMPLEMENTATION
#include <stb_sprintf.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    char buf[64];
    stbsp_snprintf(buf, sizeof(buf), "val=%d hex=0x%x", 42, 255);
    printf("stb-sprintf: %s\n", buf);
    return strcmp(buf, "val=42 hex=0xff") == 0 ? 0 : 1;
}
