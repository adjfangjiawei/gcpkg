#include <fftw3.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    const int N = 32;
    double *in = fftw_alloc_real(N);
    fftw_complex *out = fftw_alloc_complex(N / 2 + 1);
    for (int i = 0; i < N; ++i) in[i] = sin(2.0 * 3.141592653589793 * 4.0 * i / N);
    fftw_plan p = fftw_plan_dft_r2c_1d(N, in, out, FFTW_ESTIMATE);
    fftw_execute(p);
    double mag4 = hypot(out[4][0], out[4][1]);
    fftw_destroy_plan(p);
    fftw_free(in); fftw_free(out);
    if (fabs(mag4 - 16.0) > 1e-9) return 1;
    printf("fftw R2C spectrum OK: bin[4] mag=%.3f\n", mag4);
    return 0;
}
