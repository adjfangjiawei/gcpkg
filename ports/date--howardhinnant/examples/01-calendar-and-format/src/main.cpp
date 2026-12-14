#include <cassert>
#include <date/date.h>
#include <date/iso_week.h>
#include <iostream>
#include <sstream>

int main() {
    using namespace date;
    auto d = 2026_y / December / 14;
    assert(d.ok());
    std::ostringstream oss;
    oss << d;
    assert(oss.str() == "2026-12-14");
    iso_week::year_weeknum_weekday iw{sys_days{d}};
    assert(iw.ok());
    std::cout << "date calendar=" << oss.str() << " iso_week=" << iw << "\n";
    return 0;
}
