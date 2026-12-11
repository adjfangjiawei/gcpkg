#include <xsimd/xsimd.hpp>
#include <cstdio>

int main() {
    using batch_t = xsimd::batch<double>;
    batch_t a(1.5), b(2.5);
    batch_t c = a + b;
    double sum = xsimd::reduce_add(c);
    std::printf("xsimd arch=%s lanes=%zu sum=%.1f\n",
                xsimd::default_arch::name(), batch_t::size, sum);
    return (sum == 4.0 * static_cast<double>(batch_t::size)) ? 0 : 1;
}
