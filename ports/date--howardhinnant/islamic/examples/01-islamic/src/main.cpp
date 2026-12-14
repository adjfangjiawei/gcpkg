#include <cassert>
#include <date/islamic.h>
#include <iostream>

int main() {
    auto sd = date::sys_days{date::year{2026} / 12 / 14};
    islamic::year_month_day hd{sd};
    assert(hd.ok());
    assert(static_cast<int>(hd.year()) > 1400);
    std::cout << "islamic=" << hd << "\n";
    return 0;
}
