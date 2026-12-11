#include <toml++/toml.hpp>
#include <cstdio>

int main() {
    auto tbl = toml::parse("name = 'gcpkg'\ncount = 7\n");
    auto count = tbl["count"].value_or(0);
    std::printf("toml++ count=%d\n", count);
    return count == 7 ? 0 : 1;
}
