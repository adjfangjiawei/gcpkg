#define DR_WAV_IMPLEMENTATION
#include <dr_wav.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    drwav_data_format fmt = {0};
    fmt.container = drwav_container_riff;
    fmt.format = DR_WAVE_FORMAT_IEEE_FLOAT;
    fmt.channels = 2;
    fmt.sampleRate = 48000;
    fmt.bitsPerSample = 32;

    void *buf = NULL;
    size_t sz = 0;
    drwav w;
    if (!drwav_init_memory_write(&w, &buf, &sz, &fmt, NULL)) return 1;
    float frames[512 * 2];
    for (int i = 0; i < 512; ++i) {
        frames[2*i] = (float)i / 512.0f;
        frames[2*i + 1] = -(float)i / 512.0f;
    }
    drwav_write_pcm_frames(&w, 512, frames);
    drwav_uninit(&w);

    drwav r;
    if (!drwav_init_memory(&r, buf, sz, NULL)) return 2;
    if (!drwav_seek_to_pcm_frame(&r, 256)) return 3;
    float out[2] = {0};
    if (drwav_read_pcm_frames_f32(&r, 1, out) != 1) return 4;
    drwav_uninit(&r);
    drwav_free(buf, NULL);

    if (fabsf(out[0] - 0.5f) > 1e-5f || fabsf(out[1] + 0.5f) > 1e-5f) return 5;
    printf("dr-wav float32 seek OK: frame[256]=(%.3f, %.3f)\n", out[0], out[1]);
    return 0;
}
