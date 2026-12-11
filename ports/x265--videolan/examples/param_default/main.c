#include <x265.h>
#include <stdio.h>

int main(void) {
    x265_param *param = x265_param_alloc();
    if (!param) return 1;
    if (x265_param_default_preset(param, "ultrafast", "zerolatency") != 0) {
        x265_param_free(param);
        return 2;
    }
    printf("x265 build=%d version=%s\n", X265_BUILD, x265_version_str);
    x265_param_free(param);
    return 0;
}
