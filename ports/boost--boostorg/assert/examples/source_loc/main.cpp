#include <boost/assert.hpp>
#include <boost/assert/source_location.hpp>
#include <iostream>

int main() {
    BOOST_ASSERT(2 + 2 == 4);
    auto loc = BOOST_CURRENT_LOCATION;
    std::cout << "boost-assert ok line=" << loc.line() << "\n";
    return loc.line() > 0 ? 0 : 1;
}
