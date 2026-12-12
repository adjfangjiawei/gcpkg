#include <cstdint>
#include <termcolor/termcolor.hpp>
#include <cassert>
#include <iostream>
#include <sstream>
#include <string>

int main() {
    /* Force ANSI color codes into a stringstream and verify escape sequences. */
    std::ostringstream oss;
    oss << termcolor::colorize << termcolor::bold << termcolor::green
        << "gcpkg" << termcolor::reset;
    std::string out = oss.str();
    assert(out.find("\033[1m") != std::string::npos);
    assert(out.find("\033[32m") != std::string::npos);
    assert(out.find("\033[00m") != std::string::npos);
    assert(out.find("gcpkg") != std::string::npos);

    std::cout << "termcolor ANSI emission verified (" << out.size() << " bytes)\n";
    return 0;
}
