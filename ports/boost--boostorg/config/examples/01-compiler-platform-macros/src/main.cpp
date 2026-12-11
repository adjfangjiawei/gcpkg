#include <boost/config.hpp>
#include <iostream>
int main() {
    std::cout << "Boost.Config compiler=" << BOOST_COMPILER
              << " stdlib=" << BOOST_STDLIB << " platform=" << BOOST_PLATFORM << "\n";
    return 0;
}
