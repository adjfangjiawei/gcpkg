#include <args.hxx>
#include <cassert>
#include <iostream>
#include <vector>

int main() {
    args::ArgumentParser parser("Mode selector");
    args::Group xorGroup(parser, "Exactly one mode:", args::Group::Validators::Xor);
    args::Flag compress(xorGroup, "c", "Compress", {'c'});
    args::Flag extract(xorGroup, "x", "Extract", {'x'});
    args::ValueFlagList<std::string> tags(parser, "tag", "Tags", {'t'});
    parser.ParseArgs(std::vector<std::string>{"-c", "-t", "fast", "-t", "v2"});
    assert(compress && !extract && args::get(tags).size() == 2);
    std::cout << "args xor group: compress=1 tags=" << args::get(tags).size() << "\n";
    return 0;
}
