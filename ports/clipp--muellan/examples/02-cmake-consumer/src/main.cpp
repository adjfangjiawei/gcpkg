#include <clipp.h>
#include <iostream>
int main() {
    bool flag = false;
    auto cli = clipp::option("-f").set(flag);
    std::cout << "CMake clipp usage: " << clipp::usage_lines(cli, "app") << "\n";
    return 0;
}
