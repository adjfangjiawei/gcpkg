#define STB_SPRINTF_IMPLEMENTATION
#include <stb_sprintf.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    char buf[64];
    int n = stbsp_snprintf(buf, sizeof(buf), "val=%d hex=0x%x comm=%,d", 42, 255, 1234567);
    assert(n > 0 && strcmp(buf, "val=42 hex=0xff comm=1,234,567") == 0);
    printf("stb_sprintf: %s\n", buf);
    return 0;
}
