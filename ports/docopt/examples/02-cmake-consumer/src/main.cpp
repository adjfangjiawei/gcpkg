#include <docopt/docopt.h>
#include <iostream>
int main() {
    auto a = docopt::docopt("Usage:\n  t [-v]\n", {"-v"});
    std::cout << "CMake docopt -v=" << a["-v"].asBool() << "\n";
    return 0;
}
