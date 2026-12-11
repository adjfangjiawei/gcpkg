#include <gif_lib.h>
#include <stdio.h>

int main(void) {
    const char *s = GifErrorString(D_GIF_ERR_OPEN_FAILED);
    if (!s) return 1;
    printf("libgif GifErrorString OK: %s\n", s);
    return 0;
}
