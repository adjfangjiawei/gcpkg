#include <cassert>
#include <docopt/docopt.h>
#include <iostream>
static const char USAGE[] = R"(Naval Fate.
Usage:
  naval_fate ship move <name> <x> <y> [--speed=<kn>]
Options:
  --speed=<kn>  Speed in knots [default: 10].
)";
int main() {
    auto args = docopt::docopt(USAGE, {"ship", "move", "Enterprise", "5", "9", "--speed=25"}, true, "1.0");
    assert(args["<name>"].asString() == "Enterprise");
    assert(args["--speed"].asLong() == 25);
    std::cout << "docopt ship=" << args["<name>"].asString() << " speed=" << args["--speed"].asLong() << "\n";
    return 0;
}
