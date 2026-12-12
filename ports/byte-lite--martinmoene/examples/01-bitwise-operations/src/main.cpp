#include <cassert>
#include <iostream>
#include <nonstd/byte.hpp>

int main() {
    nonstd::byte a = nonstd::to_byte(0x0F);
    nonstd::byte b = nonstd::to_byte(0xF0);
    nonstd::byte c = a | b;
    assert(nonstd::to_integer<int>(c) == 0xFF);
    assert(nonstd::to_integer<int>(a & b) == 0x00);
    std::cout << "byte-lite 0x0F|0xF0 = 0x" << std::hex << nonstd::to_integer<int>(c) << "\n";
    return 0;
}
