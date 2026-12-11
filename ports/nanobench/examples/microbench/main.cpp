#define ANKERL_NANOBENCH_IMPLEMENT
#include <nanobench.h>
#include <cstdio>

int main() {
    uint64_t x = 1;
    ankerl::nanobench::Bench().epochs(1).epochIterations(100).output(nullptr).run("inc", [&] {
        ankerl::nanobench::doNotOptimizeAway(++x);
    });
    std::printf("nanobench final x=%llu\n", (unsigned long long)x);
    return x > 100 ? 0 : 1;
}
