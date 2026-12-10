#include <argparse/argparse.hpp>
#include <cassert>
#include <iostream>

int main() {
    argparse::ArgumentParser program("calc", "1.0");
    program.add_argument("value").scan<'i', int>();
    program.add_argument("-m", "--mult").default_value(2).scan<'i', int>();
    program.add_argument("--verbose").flag();
    program.parse_args({"calc", "21", "--mult", "2", "--verbose"});
    int out = program.get<int>("value") * program.get<int>("--mult");
    assert(out == 42 && program.get<bool>("--verbose"));
    std::cout << "argparse basic out=" << out << "\n";
    return 0;
}
