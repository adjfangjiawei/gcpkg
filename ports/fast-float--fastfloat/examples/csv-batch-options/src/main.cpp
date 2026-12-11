#include <fast_float/fast_float.h>
#include <cmath>
#include <iostream>
#include <string_view>

int main() {
    std::string_view csv = "1.5,2.25,-0.75,1e2";
    const char *p = csv.data();
    const char *end = p + csv.size();
    double sum = 0.0;
    while (p < end) {
        double v = 0.0;
        auto r = fast_float::from_chars(p, end, v);
        if (r.ec != std::errc()) return 1;
        sum += v;
        p = (r.ptr < end && *r.ptr == ',') ? r.ptr + 1 : r.ptr;
    }
    if (std::fabs(sum - 103.0) > 1e-12) return 2;
    std::cout << "fast-float CSV sum OK: " << sum << "\n";
    return 0;
}
