#include <llvm/ADT/SmallVector.h>
#include <llvm/Support/BLAKE3.h>
#include <llvm/Support/raw_ostream.h>
#include <cassert>
#include <cstdio>
#include <string>

int main() {
    llvm::SmallVector<int, 4> vec = {1, 2, 3, 4, 5};
    assert(vec.size() == 5);
    auto digest = llvm::BLAKE3::hash<32>(llvm::arrayRefFromStringRef("gcpkg-llvm-support"));
    std::string rendered;
    llvm::raw_string_ostream os(rendered);
    for (uint8_t b : digest) {
        char buf[3];
        std::snprintf(buf, sizeof(buf), "%02x", static_cast<unsigned>(b));
        os << buf;
    }
    os.flush();
    assert(rendered.size() == 64);
    std::printf("blake3=%s vec_size=%zu\n", rendered.c_str(), vec.size());
    return 0;
}
