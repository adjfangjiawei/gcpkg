#define DR_WAV_IMPLEMENTATION
#include <dr_wav.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    drwav_data_format fmt = {0};
    fmt.container = drwav_container_riff;
    fmt.format = DR_WAVE_FORMAT_PCM;
    fmt.channels = 1;
    fmt.sampleRate = 44100;
    fmt.bitsPerSample = 16;

    void *wavData = NULL;
    size_t wavSize = 0;
    drwav writer;
    if (!drwav_init_memory_write(&writer, &wavData, &wavSize, &fmt, NULL)) {
        fprintf(stderr, "init_memory_write failed\n");
        return 1;
    }
    drwav_int16 samples[1024];
    for (int i = 0; i < 1024; ++i) {
        samples[i] = (drwav_int16)(sin(2.0 * 3.14159265 * 440.0 * i / 44100.0) * 16000.0);
    }
    drwav_uint64 written = drwav_write_pcm_frames(&writer, 1024, samples);
    drwav_uninit(&writer);
    if (written != 1024 || wavSize == 0) return 2;

    drwav reader;
    if (!drwav_init_memory(&reader, wavData, wavSize, NULL)) return 3;
    drwav_int16 decoded[1024];
    drwav_uint64 read = drwav_read_pcm_frames_s16(&reader, 1024, decoded);
    drwav_uninit(&reader);
    drwav_free(wavData, NULL);

    if (read != 1024 || decoded[100] != samples[100]) return 4;
    printf("dr-wav roundtrip OK: %llu frames, sample[100]=%d\n",
           (unsigned long long)read, decoded[100]);
    return 0;
}
