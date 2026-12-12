#include <CLI/CLI.hpp>
#include <cassert>
#include <iostream>
#include <string>

int main() {
    CLI::App app{"Demo CLI11"};
    int port = 80;
    std::string mode = "dev";
    app.add_option("-p,--port", port, "Port")->check(CLI::Range(1, 65535));
    app.add_option("-m,--mode", mode, "Mode")->check(CLI::IsMember({"dev", "prod"}));
    const char *argv[] = {"demo", "--port", "8080", "--mode", "prod"};
    app.parse(5, argv);
    assert(port == 8080 && mode == "prod");
    std::cout << "CLI11 port=" << port << " mode=" << mode << "\n";
    return 0;
}
