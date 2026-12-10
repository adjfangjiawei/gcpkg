#include <magic.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    magic_t m = magic_open(MAGIC_NONE);
    if (!m || magic_load(m, NULL) != 0) return 1;
    static const unsigned char png_hdr[24] = {
        0x89,'P','N','G',0x0d,0x0a,0x1a,0x0a,
        0,0,0,13,'I','H','D','R', 0,0,0,16, 0,0,0,16
    };
    const char *desc = magic_buffer(m, png_hdr, sizeof(png_hdr));
    if (!desc || !strstr(desc, "PNG")) { magic_close(m); return 2; }
    printf("libmagic PNG detection OK: %s\n", desc);
    magic_close(m);
    return 0;
}
