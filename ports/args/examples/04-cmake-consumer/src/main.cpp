#include <args.hxx>
#include <iostream>
#include <vector>

int main() {
    args::ArgumentParser p("cm");
    args::ValueFlag<int> k(p, "k", "k", {'k'}, 5);
    p.ParseArgs(std::vector<std::string>{});
    std::cout << "CMake args k=" << args::get(k) << "\n";
    return 0;
}
