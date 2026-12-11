#include <args.hxx>
#include <cassert>
#include <iostream>
#include <vector>

int main() {
    args::ArgumentParser parser("Demo parser");
    args::Flag verbose(parser, "verbose", "Verbose output", {'v', "verbose"});
    args::ValueFlag<int> threads(parser, "N", "Threads", {'j', "jobs"}, 1);
    args::Positional<std::string> target(parser, "target", "Target file");
    parser.ParseArgs(std::vector<std::string>{"-v", "-j", "8", "main.cpp"});
    assert(verbose && args::get(threads) == 8 && args::get(target) == "main.cpp");
    std::cout << "args basic: jobs=" << args::get(threads) << " target=" << args::get(target) << "\n";
    return 0;
}
