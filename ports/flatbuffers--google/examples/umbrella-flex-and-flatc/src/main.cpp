#include <flatbuffers/flexbuffers.h>
#include <cstdlib>
#include <iostream>

int main() {
    flexbuffers::Builder b;
    b.Map([&]() { b.Int("answer", 42); });
    b.Finish();
    if (flexbuffers::GetRoot(b.GetBuffer()).AsMap()["answer"].AsInt32() != 42) return 1;
    if (std::system("flatc --version >/dev/null") != 0) return 2;
    std::cout << "flatbuffers umbrella OK: libflatbuffers + flatc verified\n";
    return 0;
}
