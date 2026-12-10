#include <nonstd/expected.hpp>
#include <iostream>
#include <string>

nonstd::expected<double, std::string> safe_div(double a, double b) {
    if (b == 0.0) return nonstd::make_unexpected(std::string("div-by-zero"));
    return a / b;
}

int main() {
    auto r1 = safe_div(84.0, 2.0);
    auto r2 = safe_div(1.0, 0.0);
    if (!r1 || *r1 != 42.0 || r2.has_value()) return 1;
    std::cout << "expected-lite OK: r1=" << *r1 << " err=" << r2.error() << "\n";
    return 0;
}
