#include <soxr.h>
#include <stdio.h>

int main(void) {
    float in[64] = {0};
    float out[128] = {0};
    size_t idone = 0, odone = 0;
    soxr_error_t err = soxr_oneshot(44100.0, 48000.0, 1, in, 64, &idone, out, 128, &odone, NULL, NULL, NULL);
    printf("libsoxr version=%s err=%s odone=%zu\n", soxr_version(), err ? err : "none", odone);
    return err == NULL ? 0 : 1;
}
