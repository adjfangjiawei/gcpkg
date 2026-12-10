#include <argparse/argparse.hpp>
#include <iostream>

int main() {
    argparse::ArgumentParser p("demo");
    p.add_argument("-n").default_value(7).scan<'i', int>();
    p.parse_args({"demo"});
    std::cout << "CMake argparse n=" << p.get<int>("-n") << "\n";
    return 0;
}
