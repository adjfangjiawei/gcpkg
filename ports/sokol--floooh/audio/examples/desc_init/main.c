#include <sokol_audio.h>
#include <stdio.h>

int main(void) {
    saudio_desc d = {0};
    d.sample_rate = 48000;
    d.num_channels = 2;
    printf("sokol-audio rate=%d ch=%d\n", d.sample_rate, d.num_channels);
    return d.sample_rate == 48000 ? 0 : 1;
}
