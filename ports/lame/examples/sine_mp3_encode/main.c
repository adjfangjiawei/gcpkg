#include <lame/lame.h>
#include <math.h>
#include <stdio.h>
#include <stdint.h>

int main(void) {
    lame_global_flags *gfp = lame_init();
    if (!gfp) return 1;
    lame_set_in_samplerate(gfp, 44100);
    lame_set_num_channels(gfp, 2);
    lame_set_brate(gfp, 128);
    lame_set_quality(gfp, 5);
    if (lame_init_params(gfp) < 0) return 2;

    short pcm_l[1152], pcm_r[1152];
    for (int i = 0; i < 1152; ++i) {
        short s = (short)(16000.0 * sin(2.0 * 3.141592653589793 * 440.0 * i / 44100.0));
        pcm_l[i] = s;
        pcm_r[i] = s;
    }
    unsigned char mp3[8192];
    int n1 = lame_encode_buffer(gfp, pcm_l, pcm_r, 1152, mp3, sizeof(mp3));
    int n2 = lame_encode_flush(gfp, mp3, sizeof(mp3));
    printf("lame %s encoded %d + %d bytes\n", get_lame_version(), n1, n2);
    lame_close(gfp);
    return (n1 >= 0 && n2 > 0) ? 0 : 3;
}
