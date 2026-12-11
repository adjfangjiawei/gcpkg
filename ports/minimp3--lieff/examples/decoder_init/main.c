#define MINIMP3_IMPLEMENTATION
#include <minimp3.h>
#include <stdio.h>

int main(void) {
    mp3dec_t dec;
    mp3dec_init(&dec);
    unsigned char empty[16] = {0};
    mp3d_sample_t pcm[MINIMP3_MAX_SAMPLES_PER_FRAME];
    mp3dec_frame_info_t info;
    int samples = mp3dec_decode_frame(&dec, empty, sizeof(empty), pcm, &info);
    printf("minimp3 init OK samples=%d\n", samples);
    return samples == 0 ? 0 : 1;
}
