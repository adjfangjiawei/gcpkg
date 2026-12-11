#include <nonstd/optional.hpp>
#include <cstdio>

int main() {
    nonstd::optional<int> a;
    nonstd::optional<int> b(42);
    std::printf("optional-lite a=%d b=%d\n", a.value_or(-1), b.value_or(0));
    return (!a.has_value() && b.value() == 42) ? 0 : 1;
}
