#include <dragonbox/dragonbox.h>
#include <iostream>

int main() {
    auto v = jkj::dragonbox::to_decimal(123.456);
    if (v.significand != 123456 || v.exponent != -3) return 1;
    std::cout << "dragonbox to_decimal OK: sig=" << v.significand
              << " exp=" << v.exponent << "\n";
    return 0;
}
