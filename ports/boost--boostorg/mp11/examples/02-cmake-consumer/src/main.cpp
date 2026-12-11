#include <boost/mp11/algorithm.hpp>
#include <iostream>
int main() {
    int sum = 0;
    boost::mp11::mp_for_each<boost::mp11::mp_iota_c<5>>([&](auto I) { sum += int(I); });
    std::cout << "CMake boost-mp11 sum=" << sum << "\n";
    return 0;
}
