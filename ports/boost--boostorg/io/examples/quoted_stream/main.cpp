#include <boost/io/quoted.hpp>
#include <iostream>
#include <sstream>

int main() {
    std::ostringstream oss;
    oss << boost::io::quoted("gcpkg");
    std::cout << "boost-io " << oss.str() << "\n";
    return (oss.str() == "\"gcpkg\"") ? 0 : 1;
}
