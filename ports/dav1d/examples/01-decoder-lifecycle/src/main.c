#include <assert.h>
#include <dav1d/dav1d.h>
#include <stdio.h>
int main(void) {
    Dav1dSettings settings;
    dav1d_default_settings(&settings);
    settings.n_threads = 2;
    Dav1dContext *ctx = NULL;
    assert(dav1d_open(&ctx, &settings) == 0 && ctx != NULL);
    printf("dav1d AV1 decoder opened OK (version=%s)\n", dav1d_version());
    dav1d_close(&ctx);
    return 0;
}
