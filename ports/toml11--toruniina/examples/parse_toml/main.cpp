#include <toml.hpp>
#include <cstdio>
#include <sstream>

int main() {
    std::istringstream iss("title = \"gcpkg\"\nport = 8080\n");
    auto data = toml::parse(iss);
    auto title = toml::find<std::string>(data, "title");
    auto port = toml::find<int>(data, "port");
    std::printf("toml11 title=%s port=%d\n", title.c_str(), port);
    return port == 8080 ? 0 : 1;
}
