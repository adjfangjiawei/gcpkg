#include <pprint.hpp>
#include <iostream>
#include <map>
#include <sstream>
#include <vector>

int main() {
    std::ostringstream oss;
    pprint::PrettyPrinter printer(oss);
    printer.print(std::vector<int>{1, 2, 3, 5, 8});
    printer.print(std::map<std::string, int>{{"a", 1}, {"b", 2}});
    std::cout << "pprint bytes=" << oss.str().size() << "\n";
    return oss.str().empty() ? 1 : 0;
}
