#include <cassert>
#include <cista/reflection/for_each_field.h>
#include <iostream>

struct Metrics {
    int latency = 10;
    int throughput = 32;
};

int main() {
    Metrics m;
    int sum = 0;
    cista::for_each_field(m, [&](auto &&f) { sum += f; });
    assert(sum == 42);
    std::cout << "cista reflection sum=" << sum << "\n";
    return 0;
}
