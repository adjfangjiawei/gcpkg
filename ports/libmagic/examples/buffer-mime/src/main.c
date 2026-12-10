#include <magic.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    magic_t m = magic_open(MAGIC_MIME_TYPE);
    if (!m) return 1;
    if (magic_load(m, NULL) != 0) {
        fprintf(stderr, "magic_load: %s\n", magic_error(m));
        magic_close(m);
        return 2;
    }
    const char *sample = "#!/bin/sh\necho hello\n";
    const char *mime = magic_buffer(m, sample, strlen(sample));
    if (!mime) { magic_close(m); return 3; }
    printf("libmagic buffer MIME OK: %s (ver=%d)\n", mime, magic_version());
    magic_close(m);
    return 0;
}
