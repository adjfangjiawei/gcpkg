#include <tl/expected.hpp>
#include <iostream>
#include <string>

tl::expected<int, std::string> parse_pos(const std::string &s) {
    int v = std::stoi(s);
    if (v <= 0) return tl::unexpected(std::string("non-positive"));
    return v;
}

int main() {
    auto ok = parse_pos("21").map([](int v) { return v * 2; });
    auto err = parse_pos("-5").map([](int v) { return v * 2; });
    if (!ok || *ok != 42 || err.has_value() || err.error() != "non-positive") return 1;
    std::cout << "tl::expected monadic OK: val=" << *ok << " err=" << err.error() << "\n";
    return 0;
}
