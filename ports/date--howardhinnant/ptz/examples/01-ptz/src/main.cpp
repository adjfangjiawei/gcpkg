#include <cassert>
#include <date/ptz.h>
#include <iostream>

int main() {
    Posix::time_zone tz{"EST5EDT,M3.2.0,M11.1.0"};
    assert(tz.name() == "EST5EDT,M3.2.0,M11.1.0");
    auto info = tz.get_info(date::sys_days{date::year{2026} / 7 / 1});
    assert(info.offset == std::chrono::hours{-4});
    std::cout << "ptz=" << tz.name() << " abbrev=" << info.abbrev << "\n";
    return 0;
}
