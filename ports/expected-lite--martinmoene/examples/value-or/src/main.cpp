#include <nonstd/expected.hpp>
#include <cassert>
#include <iostream>

int main() {
    nonstd::expected<int, int> missing = nonstd::make_unexpected(404);
    int v = missing.value_or(7);
    assert(v == 7 && missing.error() == 404);
    std::cout << "expected-lite value_or verified: " << v << "\n";
    return 0;
}
