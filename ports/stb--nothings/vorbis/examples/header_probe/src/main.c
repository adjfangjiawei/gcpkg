#include <stb_vorbis.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    unsigned char bad[16] = { 0 };
    int err = VORBIS__no_error;
    stb_vorbis *v = stb_vorbis_open_memory(bad, (int)sizeof(bad), &err, NULL);
    assert(v == NULL && err != VORBIS__no_error);
    printf("stb_vorbis linked library verified (invalid-input err=%d)\n", err);
    return 0;
}
