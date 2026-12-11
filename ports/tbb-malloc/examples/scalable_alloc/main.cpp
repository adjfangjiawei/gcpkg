#include <oneapi/tbb/scalable_allocator.h>
#include <cstdio>

int main() {
    int* p = static_cast<int*>(scalable_malloc(16 * sizeof(int)));
    if (!p) return 1;
    p[0] = 77;
    int v = p[0];
    scalable_free(p);
    std::printf("tbb-malloc ok v=%d\n", v);
    return v == 77 ? 0 : 1;
}
