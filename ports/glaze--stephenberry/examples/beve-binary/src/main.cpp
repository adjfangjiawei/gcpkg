#include <glaze/glaze.hpp>
#include <iostream>
#include <string>

struct Metric {
    std::string key;
    double value{};
};

int main() {
    Metric m{"latency_ms", 1.25};
    std::string bin{};
    if (auto ec = glz::write_beve(m, bin); ec) return 1;
    Metric out{};
    if (auto ec = glz::read_beve(out, bin); ec) return 2;
    if (out.key != "latency_ms" || out.value != 1.25) return 3;
    std::cout << "glaze BEVE binary OK: bytes=" << bin.size() << " val=" << out.value << "\n";
    return 0;
}
