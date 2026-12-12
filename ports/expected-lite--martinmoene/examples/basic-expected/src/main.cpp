#include <nonstd/expected.hpp>
#include <cassert>
#include <iostream>
#include <string>

static nonstd::expected<double, std::string> safe_div(double a, double b) {
    if (b == 0.0) return nonstd::make_unexpected(std::string("div-by-zero"));
    return a / b;
}

int main() {
    auto r1 = safe_div(84.0, 2.0);
    auto r2 = safe_div(1.0, 0.0);
    assert(r1.has_value() && *r1 == 42.0);
    assert(!r2.has_value() && r2.error() == "div-by-zero");
    std::cout << "expected-lite verified: r1=" << *r1 << " err=" << r2.error() << "\n";
    return 0;
}
