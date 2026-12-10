#include <CLI/CLI.hpp>
#include <cassert>
#include <iostream>
int main() {
    CLI::App app{"Tool"};
    auto *sub = app.add_subcommand("build");
    bool release = false;
    sub->add_flag("-r,--release", release);
    const char *argv[] = {"tool", "build", "--release"};
    app.parse(3, argv);
    assert(sub->parsed() && release);
    std::cout << "CMake CLI11 subcommand build release=" << release << "\n";
    return 0;
}
