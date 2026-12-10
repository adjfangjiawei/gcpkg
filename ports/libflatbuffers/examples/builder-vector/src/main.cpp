#include <flatbuffers/flatbuffers.h>
#include <iostream>
#include <vector>

int main() {
    flatbuffers::FlatBufferBuilder fbb(256);
    std::vector<int32_t> nums = {10, 20, 30, 40};
    auto vec = fbb.CreateVector(nums);
    auto str = fbb.CreateString("hello-flatbuffers");
    (void)vec;
    fbb.Finish(str);
    if (fbb.GetSize() == 0) return 1;
    std::cout << "libflatbuffers FlatBufferBuilder OK: bytes=" << fbb.GetSize() << "\n";
    return 0;
}
