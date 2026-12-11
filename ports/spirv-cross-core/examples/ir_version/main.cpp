#include <spirv_cross/spirv_cross.hpp>
#include <cstdio>

int main() {
    std::printf("spirv-cross-core spv_magic=0x%x\n", spv::MagicNumber);
    return spv::MagicNumber == 0x07230203u ? 0 : 1;
}
