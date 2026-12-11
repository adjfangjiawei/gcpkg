#include <libavutil/avutil.h>
#include <libavutil/mathematics.h>
#include <libavutil/rational.h>
#include <stdio.h>

int main(void) {
    AVRational a = av_make_q(1, 30);
    AVRational b = av_make_q(1, 60);
    AVRational sum = av_add_q(a, b);
    int64_t pts = av_rescale_q(30, av_make_q(1, 30), av_make_q(1, 90000));
    if (sum.num != 1 || sum.den != 20 || pts != 90000) return 1;
    printf("ffmpeg-avutil OK: ver=%s sum=%d/%d pts=%lld\n",
           av_version_info(), sum.num, sum.den, (long long)pts);
    return 0;
}
