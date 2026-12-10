#include <cassert>
#include <date/date.h>
#include <iostream>
#include <sstream>
int main() {
    using namespace date;
    auto d = 2026_y / December / 10;
    assert(d.ok());
    std::ostringstream oss;
    oss << d;
    assert(oss.str() == "2026-12-10");
    std::cout << "date calendar=" << oss.str() << " weekday=" << weekday{d} << "\n";
    return 0;
}
