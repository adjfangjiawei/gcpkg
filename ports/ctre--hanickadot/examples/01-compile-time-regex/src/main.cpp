#include <cassert>
#include <ctre.hpp>
#include <iostream>
#include <string_view>

int main() {
    std::string_view input = "version=1.2.3";
    auto m = ctre::match<R"(([a-z]+)=([0-9]+)\.([0-9]+)\.([0-9]+))">(input);
    assert(m && m.get<1>().to_view() == "version" && m.get<2>().to_view() == "1" && m.get<4>().to_view() == "3");
    std::cout << "CTRE matched key=" << m.get<1>().to_view()
              << " version=" << m.get<2>().to_view() << "." << m.get<3>().to_view() << "." << m.get<4>().to_view() << "\n";
    return 0;
}
