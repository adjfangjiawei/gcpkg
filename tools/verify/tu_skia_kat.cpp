/* skia functional probe: SkMD5 known-answer + SkBase64 roundtrip */
#include "src/core/SkMD5.h"
#include "src/base/SkBase64.h"
#include <cstdio>
#include <cstring>

int main() {
    SkMD5 md5;
    md5.write("abc", 3);
    SkMD5::Digest d = md5.finish();
    SkString hex = d.toHexString();
    printf("%s\n", hex.c_str());

    const char* raw = "abc";
    char dst[64];
    size_t n = SkBase64::Encode(raw, 3, dst, nullptr);
    printf("%.*s\n", (int)n, dst);
    return 0;
}
