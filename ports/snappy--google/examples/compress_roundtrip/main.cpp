#include <snappy.h>
#include <cstdio>
#include <string>

int main() {
    std::string input = "gcpkg snappy round-trip test payload repeated repeated repeated!";
    std::string compressed, output;
    snappy::Compress(input.data(), input.size(), &compressed);
    bool ok = snappy::Uncompress(compressed.data(), compressed.size(), &output);
    std::printf("snappy ok=%d orig=%zu comp=%zu\n", ok ? 1 : 0, input.size(), compressed.size());
    return (ok && output == input) ? 0 : 1;
}
