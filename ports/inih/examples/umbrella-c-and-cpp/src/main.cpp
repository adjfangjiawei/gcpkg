#include <INIReader.h>
#include <ini.h>
#include <iostream>

int main() {
    std::string s = "[pkg]\nver = 58\n";
    INIReader r(s.data(), s.size());
    if (r.ParseError() != 0 || r.GetInteger("pkg", "ver", 0) != 58) return 1;
    std::cout << "inih umbrella OK: ver=" << r.GetInteger("pkg", "ver", 0) << "\n";
    return 0;
}
