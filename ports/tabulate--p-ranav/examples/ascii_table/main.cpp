#include <tabulate/table.hpp>
#include <iostream>

int main() {
    tabulate::Table t;
    t.add_row({"Port", "Layer"});
    t.add_row({"tabulate", "L0"});
    std::cout << t << "\n";
    return 0;
}
