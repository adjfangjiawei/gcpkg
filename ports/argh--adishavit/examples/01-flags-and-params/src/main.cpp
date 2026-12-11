#include <argh.h>
#include <cassert>
#include <iostream>

int main() {
    const char *argv[] = { "tool", "-v", "--output=out.txt", "input.dat" };
    argh::parser cmdl(4, argv);
    assert(cmdl[{"-v", "--verbose"}]);
    assert(cmdl("output").str() == "out.txt");
    assert(cmdl[1] == "input.dat");
    std::cout << "argh: verbose=" << cmdl["-v"] << " output=" << cmdl("output").str()
              << " pos1=" << cmdl[1] << "\n";
    return 0;
}
