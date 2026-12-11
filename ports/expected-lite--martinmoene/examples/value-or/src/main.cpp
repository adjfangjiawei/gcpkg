#include <nonstd/expected.hpp>
#include <iostream>

int main() {
    nonstd::expected<int, int> missing = nonstd::make_unexpected(404);
    int v = missing.value_or(7);
    if (v != 7) return 1;
    std::cout << "expected-lite value_or OK: " << v << "\n";
    return 0;
}
