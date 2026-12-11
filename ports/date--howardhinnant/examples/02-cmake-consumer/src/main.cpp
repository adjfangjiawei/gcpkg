#include <date/date.h>
#include <iostream>
int main() {
    using namespace date;
    std::cout << "CMake date=" << (2025_y / January / 1) << "\n";
    return 0;
}
