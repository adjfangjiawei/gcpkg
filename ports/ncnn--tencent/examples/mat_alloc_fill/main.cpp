#include <ncnn/mat.h>
#include <cstdio>

int main() {
    ncnn::Mat m(4, 3, 2);
    m.fill(2.5f);
    std::printf("ncnn Mat w=%d h=%d c=%d v0=%.2f\n", m.w, m.h, m.c, m[0]);
    return (m.total() == 24 && m[0] == 2.5f) ? 0 : 1;
}
