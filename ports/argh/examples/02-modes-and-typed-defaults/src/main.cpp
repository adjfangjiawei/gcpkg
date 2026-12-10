#include <argh.h>
#include <cassert>
#include <iostream>

int main() {
    const char *argv[] = { "srv", "--port", "8080", "--rate", "2.5" };
    argh::parser cmdl(5, argv, argh::parser::PREFER_PARAM_FOR_UNREG_OPTION);
    int port = 0, workers = 0;
    double rate = 0.0;
    cmdl("port", 80) >> port;
    cmdl("workers", 4) >> workers;
    cmdl("rate", 1.0) >> rate;
    assert(port == 8080 && workers == 4 && rate > 2.4);
    std::cout << "argh typed: port=" << port << " workers=" << workers << " rate=" << rate << "\n";
    return 0;
}
