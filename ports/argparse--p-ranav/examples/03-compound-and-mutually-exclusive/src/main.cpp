#include <argparse/argparse.hpp>
#include <cassert>
#include <iostream>
#include <vector>

int main() {
    argparse::ArgumentParser p("batch");
    p.add_argument("--files").nargs(1, 5);
    auto &group = p.add_mutually_exclusive_group();
    group.add_argument("--json").flag();
    group.add_argument("--yaml").flag();

    p.parse_args({"batch", "--files", "a.c", "b.c", "--yaml"});
    auto files = p.get<std::vector<std::string>>("--files");
    assert(files.size() == 2 && p.get<bool>("--yaml") && !p.get<bool>("--json"));
    std::cout << "argparse group: yaml=1 files=" << files.size() << "\n";
    return 0;
}
