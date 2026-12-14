#include <cassert>
#include <date/solar_hijri.h>
#include <iostream>

int main() {
    auto sd = date::sys_days{date::year{2026} / 12 / 14};
    solar_hijri::year_month_day sh{sd};
    assert(sh.ok());
    assert(static_cast<int>(sh.year()) >= 1405);
    std::cout << "solar_hijri=" << sh << "\n";
    return 0;
}
