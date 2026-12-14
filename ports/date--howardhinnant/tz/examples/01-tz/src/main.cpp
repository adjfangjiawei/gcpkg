#include <cassert>
#include <date/tz.h>
#include <iostream>

int main() {
    auto* utc = date::locate_zone("Etc/UTC");
    assert(utc != nullptr);
    auto zt = date::make_zoned(utc, date::sys_days{date::year{2026} / 12 / 14});
    assert(zt.get_info().offset == std::chrono::seconds{0});
    std::cout << "tz=" << utc->name() << " zoned=" << zt << "\n";
    return 0;
}
