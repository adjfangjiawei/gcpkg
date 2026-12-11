#include <hwy/highway.h>
#include <cmath>
#include <iostream>

namespace hn = hwy::HWY_NAMESPACE;

int main() {
    const hn::ScalableTag<float> d;
    const size_t N = hn::Lanes(d);
    auto va = hn::Iota(d, 1.0f);
    auto vb = hn::Set(d, 2.0f);
    float sum = hn::ReduceSum(d, hn::Mul(va, vb));
    float expected = float(N * (N + 1));
    if (std::fabs(sum - expected) > 1e-4f) return 1;
    std::cout << "highway SIMD OK: target=" << hwy::TargetName(HWY_TARGET)
              << " lanes=" << N << " sum=" << sum << "\n";
    return 0;
}
