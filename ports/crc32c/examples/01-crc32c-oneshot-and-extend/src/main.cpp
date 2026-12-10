#include <cassert>
#include <crc32c/crc32c.h>
#include <iostream>
int main() {
    uint32_t c1 = crc32c::Crc32c("123456789");
    uint32_t c2 = crc32c::Extend(crc32c::Crc32c("12345"), reinterpret_cast<const uint8_t *>("6789"), 4);
    assert(c1 == 0xe3069283u && c1 == c2);
    std::cout << "crc32c("123456789") = 0x" << std::hex << c1 << "\n";
    return 0;
}
