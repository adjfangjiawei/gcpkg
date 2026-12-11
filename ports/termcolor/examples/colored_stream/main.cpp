#include <termcolor/termcolor.hpp>
#include <iostream>

int main() {
    std::cout << termcolor::green << "termcolor ok" << termcolor::reset << "\n";
    return 0;
}
