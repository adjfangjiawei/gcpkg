#include <samplerate.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    float in[256], out[512];
    for (int i = 0; i < 256; ++i) in[i] = sinf(2.0f * 3.14159265f * i / 32.0f);
    SRC_DATA data = {0};
    data.data_in = in;
    data.input_frames = 256;
    data.data_out = out;
    data.output_frames = 512;
    data.src_ratio = 2.0;
    int err = src_simple(&data, SRC_SINC_FASTEST, 1);
    printf("%s out_frames=%ld err=%d\n", src_get_version(), data.output_frames_gen, err);
    return (err == 0 && data.output_frames_gen > 400) ? 0 : 1;
}
