#include <ebur128.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    ebur128_state *st = ebur128_init(2, 48000, EBUR128_MODE_I | EBUR128_MODE_TRUE_PEAK);
    if (!st) return 1;
    float buf[4800 * 2];
    for (int f = 0; f < 5; ++f) {
        for (int i = 0; i < 4800; ++i) {
            float s = 0.25f * sinf(2.0f * 3.14159265f * 1000.0f * (f * 4800 + i) / 48000.0f);
            buf[2 * i] = s;
            buf[2 * i + 1] = s;
        }
        ebur128_add_frames_float(st, buf, 4800);
    }
    double lufs = 0.0, peak = 0.0;
    ebur128_loudness_global(st, &lufs);
    ebur128_true_peak(st, 0, &peak);
    printf("integrated=%.2f LUFS peak=%.3f\n", lufs, peak);
    ebur128_destroy(&st);
    return (lufs > -30.0 && lufs < 0.0 && peak > 0.2) ? 0 : 2;
}
