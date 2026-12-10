#include <gif_lib.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    const char *err = GifErrorString(E_GIF_ERR_OPEN_FAILED);
    if (!err) return 1;
    if (system("command -v giftool >/dev/null") != 0) return 2;
    printf("giflib umbrella OK: libgif (%s) + giftool CLI ready\n", err);
    return 0;
}
