#include <cassert>
#include <date/julian.h>
#include <iostream>

int main() {
    auto sd = date::sys_days{date::year{2026} / 12 / 14};
    julian::year_month_day jd{sd};
    assert(jd.ok());
    assert(jd.year() == julian::year{2026});
    std::cout << "julian=" << jd << "\n";
    return 0;
}
