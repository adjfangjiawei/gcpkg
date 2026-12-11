#include <boost/pfr.hpp>
#include <cassert>
#include <iostream>
#include <string>
struct Config { int port; std::string host; bool tls; };
int main() {
    Config c{8080, "localhost", true};
    assert(boost::pfr::tuple_size_v<Config> == 3);
    assert(boost::pfr::get<0>(c) == 8080);
    std::cout << "Boost.PFR io: " << boost::pfr::io(c) << "\n";
    return 0;
}
