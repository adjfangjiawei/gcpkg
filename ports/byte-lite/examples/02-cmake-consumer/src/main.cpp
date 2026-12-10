#include <iostream>
#include <nonstd/byte.hpp>
int main() {
    auto b = nonstd::to_byte(42);
    std::cout << "CMake byte-lite val=" << nonstd::to_integer<int>(b) << "\n";
    return 0;
}
