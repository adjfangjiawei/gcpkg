#define STB_VORBIS_HEADER_ONLY
#include <stb_vorbis.c>
#include <stdio.h>

int main(void) {
    printf("stb-vorbis header ready (VORBIS__no_error=%d)\n", VORBIS__no_error);
    return VORBIS__no_error == 0 ? 0 : 1;
}
