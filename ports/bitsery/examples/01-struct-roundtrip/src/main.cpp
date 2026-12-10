#include <bitsery/adapter/buffer.h>
#include <bitsery/bitsery.h>
#include <bitsery/traits/string.h>
#include <bitsery/traits/vector.h>
#include <cassert>
#include <cstdint>
#include <iostream>
#include <string>
#include <vector>

struct Packet {
    uint32_t id{};
    std::string label;
    std::vector<int16_t> values;
};
template <typename S> void serialize(S &s, Packet &p) {
    s.value4b(p.id);
    s.text1b(p.label, 64);
    s.container2b(p.values, 32);
}
int main() {
    Packet src{7, "gcpkg", {10, -20, 30}};
    std::vector<uint8_t> buf;
    auto written = bitsery::quickSerialization<bitsery::OutputBufferAdapter<std::vector<uint8_t>>>(buf, src);
    Packet dst{};
    auto state = bitsery::quickDeserialization<bitsery::InputBufferAdapter<std::vector<uint8_t>>>({buf.begin(), written}, dst);
    assert(state.first == bitsery::ReaderError::NoError && state.second);
    assert(dst.id == 7 && dst.label == "gcpkg" && dst.values.size() == 3);
    std::cout << "bitsery roundtrip bytes=" << written << " label=" << dst.label << "\n";
    return 0;
}
