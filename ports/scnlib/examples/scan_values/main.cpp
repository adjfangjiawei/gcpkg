#include <scn/scan.h>
#include <cstdio>

int main() {
    auto res = scn::scan<int, double>("42 3.5", "{} {}");
    if (!res) return 1;
    auto [i, d] = res->values();
    std::printf("scnlib parsed i=%d d=%.1f\n", i, d);
    return (i == 42 && d > 3.4 && d < 3.6) ? 0 : 1;
}
