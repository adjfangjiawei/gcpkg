#include <boost/leaf.hpp>
#include <iostream>
int main() {
    boost::leaf::result<int> r = 7;
    std::cout << "CMake boost-leaf val=" << r.value() << "\n";
    return 0;
}
