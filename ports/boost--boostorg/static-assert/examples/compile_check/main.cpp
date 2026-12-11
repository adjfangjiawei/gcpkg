#include <boost/static_assert.hpp>
#include <iostream>

BOOST_STATIC_ASSERT(sizeof(int) >= 4);

int main() {
    std::cout << "boost-static-assert ok\n";
    return 0;
}
