#include <kj/string.h>
#include <iostream>
int main() {
    std::cout << "CMake capnproto: " << kj::str("ok").cStr() << "\n";
    return 0;
}
