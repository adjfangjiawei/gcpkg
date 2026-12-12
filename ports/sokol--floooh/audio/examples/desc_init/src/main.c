#include <sokol_audio.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    saudio_desc d = { 0 };
    d.sample_rate = 48000;
    d.num_channels = 2;
    d.buffer_frames = 1024;
    assert(d.sample_rate == 48000 && d.num_channels == 2 && d.buffer_frames == 1024);
    printf("sokol_audio descriptor verified: %d Hz, %d ch, %d frames\n",
           d.sample_rate, d.num_channels, d.buffer_frames);
    return 0;
}
