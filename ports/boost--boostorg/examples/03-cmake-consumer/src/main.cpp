#include <boost/json.hpp>
#include <iostream>
int main() {
    boost::json::object o;
    o["version"] = 181;
    std::cout << "CMake boost: " << boost::json::serialize(o) << "\n";
    return 0;
}
