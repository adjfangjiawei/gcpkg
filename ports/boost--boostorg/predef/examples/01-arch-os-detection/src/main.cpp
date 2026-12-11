#include <boost/predef.h>
#include <iostream>
int main() {
    std::cout << "Boost.Predef OS_LINUX=" << BOOST_OS_LINUX
              << " COMP_CLANG=" << BOOST_COMP_CLANG
              << " ARCH_X86_64=" << BOOST_ARCH_X86_64 << "\n";
    return 0;
}
