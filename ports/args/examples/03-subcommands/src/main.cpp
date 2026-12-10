#include <args.hxx>
#include <cassert>
#include <iostream>
#include <vector>

int main() {
    args::ArgumentParser p("pkg");
    args::Group commands(p, "commands");
    std::string chosen;
    args::Command install(commands, "install", "Install package", [&](args::Subparser &sub) {
        args::Positional<std::string> pkg(sub, "pkg", "Package name");
        sub.Parse();
        chosen = args::get(pkg);
    });
    p.ParseArgs(std::vector<std::string>{"install", "zlib"});
    assert(chosen == "zlib");
    std::cout << "args subcommand install: " << chosen << "\n";
    return 0;
}
