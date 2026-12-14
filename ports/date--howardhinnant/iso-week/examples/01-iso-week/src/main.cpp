#include <cassert>
#include <date/iso_week.h>
#include <iostream>

int main() {
    using namespace date;
    auto ymd = 2026_y / December / 14;
    iso_week::year_weeknum_weekday iw{sys_days{ymd}};
    assert(iw.ok());
    assert(iw.weekday() == iso_week::mon);
    std::cout << "iso_week=" << iw << "\n";
    return 0;
}
