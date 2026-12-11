#include <oneapi/tbb/parallel_reduce.h>
#include <oneapi/tbb/blocked_range.h>
#include <cstdio>

int main() {
    int sum = oneapi::tbb::parallel_reduce(
        oneapi::tbb::blocked_range<int>(1, 101), 0,
        [](const oneapi::tbb::blocked_range<int>& r, int init) {
            for (int i = r.begin(); i < r.end(); ++i) init += i;
            return init;
        },
        [](int a, int b) { return a + b; });
    std::printf("tbb-core sum=%d\n", sum);
    return sum == 5050 ? 0 : 1;
}
