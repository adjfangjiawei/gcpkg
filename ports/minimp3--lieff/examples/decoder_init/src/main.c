#define MINIMP3_IMPLEMENTATION
#include <minimp3.h>
#include <minimp3_ex.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    /* 1. Low-level frame decoder API. */
    mp3dec_t dec;
    mp3dec_init(&dec);
    unsigned char empty[64] = { 0 };
    mp3d_sample_t pcm[MINIMP3_MAX_SAMPLES_PER_FRAME];
    mp3dec_frame_info_t info;
    int samples = mp3dec_decode_frame(&dec, empty, (int)sizeof(empty), pcm, &info);
    assert(samples == 0 && info.frame_bytes == 0);

    /* 2. High-level minimp3_ex buffer API. */
    mp3dec_ex_t ex;
    int rc = mp3dec_ex_open_buf(&ex, empty, sizeof(empty), MP3D_SEEK_TO_SAMPLE);
    assert(rc == 0 && ex.samples == 0);
    mp3dec_ex_close(&ex);

    printf("minimp3 low-level + minimp3_ex buffer APIs verified\n");
    return 0;
}
