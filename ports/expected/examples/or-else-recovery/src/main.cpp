#include <tl/expected.hpp>
#include <iostream>

int main() {
    tl::expected<int, int> e = tl::make_unexpected(-1);
    auto recovered = e.or_else([](int code) -> tl::expected<int, int> {
        return code == -1 ? 100 : 0;
    });
    if (!recovered || *recovered != 100) return 1;
    std::cout << "tl::expected or_else OK: " << *recovered << "\n";
    return 0;
}
