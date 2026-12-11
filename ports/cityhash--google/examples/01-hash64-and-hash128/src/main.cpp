#include <cassert>
#include <city.h>
#include <cstring>
#include <iostream>
int main() {
    const char *s = "cityhash fast non-crypto hash";
    uint64_t h64 = CityHash64(s, std::strlen(s));
    uint128 h128 = CityHash128(s, std::strlen(s));
    assert(h64 != 0 && (Uint128Low64(h128) != 0 || Uint128High64(h128) != 0));
    std::cout << "CityHash64=0x" << std::hex << h64 << " h128.lo=0x" << Uint128Low64(h128) << "\n";
    return 0;
}
