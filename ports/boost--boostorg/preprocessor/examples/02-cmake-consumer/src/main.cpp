#include <boost/preprocessor/stringize.hpp>
#include <iostream>
int main() { std::cout << "CMake boost-pp: " << BOOST_PP_STRINGIZE(gcpkg_ok) << "\n"; return 0; }
