#include <soxr-lsr.h>
#include <stdio.h>

int main(void) {
    float in[64] = {0};
    float out[128] = {0};
    SRC_DATA data = {0};
    data.data_in = in;
    data.input_frames = 64;
    data.data_out = out;
    data.output_frames = 128;
    data.src_ratio = 48000.0 / 44100.0;
    int err = src_simple(&data, SRC_SINC_FASTEST, 1);
    printf("libsoxr-lsr err=%d out_frames=%ld\n", err, data.output_frames_gen);
    return err == 0 ? 0 : 1;
}
