#include <boost/pfr.hpp>
#include <iostream>
struct Pair { int a; int b; };
int main() {
    Pair p{3, 4};
    std::cout << "CMake boost-pfr: " << boost::pfr::get<0>(p) + boost::pfr::get<1>(p) << "\n";
    return 0;
}
