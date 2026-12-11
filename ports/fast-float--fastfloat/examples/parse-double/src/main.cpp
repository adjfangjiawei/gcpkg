#include <fast_float/fast_float.h>
#include <cmath>
#include <iostream>
#include <string>

int main() {
    std::string input = "3.14159265358979323846";
    double val = 0.0;
    auto res = fast_float::from_chars(input.data(), input.data() + input.size(), val);
    if (res.ec != std::errc() || std::fabs(val - 3.141592653589793) > 1e-15) return 1;
    std::cout << "fast-float parse OK: " << val << "\n";
    return 0;
}
