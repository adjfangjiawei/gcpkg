#include <xtl/xoptional.hpp>
#include <cstdio>

int main() {
    xtl::xoptional<int> v(42);
    xtl::xoptional<int> empty = xtl::missing<int>();
    std::printf("xtl has_value=%d val=%d empty=%d\n",
                v.has_value() ? 1 : 0, v.value(), empty.has_value() ? 1 : 0);
    return (v.has_value() && v.value() == 42 && !empty.has_value()) ? 0 : 1;
}
