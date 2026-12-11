#include <cereal/archives/json.hpp>
#include <iostream>
#include <sstream>
int main() {
    std::stringstream ss;
    { cereal::JSONOutputArchive oa(ss); int v = 42; oa(CEREAL_NVP(v)); }
    std::cout << "CMake cereal: " << ss.str();
    return 0;
}
