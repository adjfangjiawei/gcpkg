#include <csv2/reader.hpp>
#include <iostream>
int main() {
    csv2::Reader<> r; r.parse("a,b\n1,2\n");
    std::cout << "CMake csv2 cols=" << r.cols() << "\n";
    return 0;
}
