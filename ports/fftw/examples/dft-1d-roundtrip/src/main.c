#include <fftw3.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    const int N = 16;
    fftw_complex *in = fftw_alloc_complex(N);
    fftw_complex *out = fftw_alloc_complex(N);
    fftw_complex *back = fftw_alloc_complex(N);
    for (int i = 0; i < N; ++i) {
        in[i][0] = cos(2.0 * 3.141592653589793 * 3.0 * i / N);
        in[i][1] = 0.0;
    }
    fftw_plan fwd = fftw_plan_dft_1d(N, in, out, FFTW_FORWARD, FFTW_ESTIMATE);
    fftw_plan inv = fftw_plan_dft_1d(N, out, back, FFTW_BACKWARD, FFTW_ESTIMATE);
    fftw_execute(fwd);
    fftw_execute(inv);

    double err = 0.0;
    for (int i = 0; i < N; ++i) {
        double d = fabs(back[i][0] / N - in[i][0]);
        if (d > err) err = d;
    }
    fftw_destroy_plan(fwd);
    fftw_destroy_plan(inv);
    fftw_free(in); fftw_free(out); fftw_free(back);
    if (err > 1e-12) return 1;
    printf("fftw 1D DFT roundtrip OK: max_err=%.2e\n", err);
    return 0;
}
