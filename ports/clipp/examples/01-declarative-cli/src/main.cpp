#include <cassert>
#include <clipp.h>
#include <iostream>
#include <string>
int main() {
    bool rec = false;
    std::string infile;
    auto cli = (clipp::value("input", infile), clipp::option("-r", "--recursive").set(rec));
    char a0[] = "app", a1[] = "data.bin", a2[] = "-r";
    char *argv[] = {a0, a1, a2};
    assert(clipp::parse(3, argv, cli));
    assert(infile == "data.bin" && rec);
    std::cout << "clipp infile=" << infile << " rec=" << rec << "\n";
    return 0;
}
