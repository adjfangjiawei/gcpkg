#include <bitsery/adapter/buffer.h>
#include <bitsery/bitsery.h>
#include <bitsery/ext/value_range.h>
#include <bitsery/traits/vector.h>
#include <cassert>
#include <cstdint>
#include <iostream>
#include <vector>

int main() {
    std::vector<uint8_t> buf;
    bitsery::Serializer<bitsery::OutputBufferAdapter<std::vector<uint8_t>>> ser{buf};
    ser.enableBitPacking([](auto &bser) {
        int a = 5, b = -3;
        bser.ext(a, bitsery::ext::ValueRange<int>{0, 15});
        bser.ext(b, bitsery::ext::ValueRange<int>{-8, 7});
    });
    ser.adapter().flush();
    auto written = ser.adapter().writtenBytesCount();

    int ra = 0, rb = 0;
    bitsery::Deserializer<bitsery::InputBufferAdapter<std::vector<uint8_t>>> des{{buf.begin(), written}};
    des.enableBitPacking([&](auto &bdes) {
        bdes.ext(ra, bitsery::ext::ValueRange<int>{0, 15});
        bdes.ext(rb, bitsery::ext::ValueRange<int>{-8, 7});
    });
    assert(ra == 5 && rb == -3 && written == 1);
    std::cout << "bitsery bit-packed 2 ints into " << written << " byte: a=" << ra << " b=" << rb << "\n";
    return 0;
}
