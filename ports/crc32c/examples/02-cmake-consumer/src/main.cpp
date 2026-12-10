#include <crc32c/crc32c.h>
#include <iostream>
int main() { std::cout << "CMake crc32c=0x" << std::hex << crc32c::Crc32c("gcpkg") << "\n"; return 0; }
