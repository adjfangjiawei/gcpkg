#include <ctre.hpp>
#include <iostream>
int main() {
    auto ok = bool(ctre::match<"[0-9]+">("12345"));
    std::cout << "CMake CTRE match=" << ok << "\n";
    return 0;
}
