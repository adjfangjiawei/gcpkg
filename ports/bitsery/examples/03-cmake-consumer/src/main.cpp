#include <bitsery/adapter/buffer.h>
#include <bitsery/bitsery.h>
#include <bitsery/traits/vector.h>
#include <iostream>
#include <vector>
int main() {
    std::vector<uint8_t> buf;
    uint32_t x = 1234, y = 0;
    bitsery::Serializer<bitsery::OutputBufferAdapter<std::vector<uint8_t>>> ser{buf};
    ser.value4b(x);
    bitsery::Deserializer<bitsery::InputBufferAdapter<std::vector<uint8_t>>> des{{buf.begin(), ser.adapter().writtenBytesCount()}};
    des.value4b(y);
    std::cout << "CMake bitsery y=" << y << "\n";
    return 0;
}
