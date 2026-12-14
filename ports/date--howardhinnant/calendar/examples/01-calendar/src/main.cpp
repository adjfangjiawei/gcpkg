#include <cassert>
#include <date/date.h>
#include <iostream>
#include <sstream>

int main() {
    using namespace date;
    auto d = 2026_y / December / 14;
    assert(d.ok());
    assert(weekday{d} == Monday);
    std::ostringstream oss;
    oss << d;
    assert(oss.str() == "2026-12-14");
    std::cout << "calendar=" << oss.str() << "\n";
    return 0;
}
