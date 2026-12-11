#include <stdint.h>
#include <x264.h>
#include <stdio.h>

int main(void) {
    x264_param_t param;
    if (x264_param_default_preset(&param, "ultrafast", "zerolatency") != 0) return 1;
    param.i_width = 320;
    param.i_height = 240;
    printf("x264 build=%d %dx%d\n", X264_BUILD, param.i_width, param.i_height);
    return X264_BUILD > 0 ? 0 : 1;
}
