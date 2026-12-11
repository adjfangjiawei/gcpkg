#include <simdutf.h>
#include <cstdio>
#include <cstring>

int main() {
    const char* s = "Hello simdutf 2026!";
    size_t len = std::strlen(s);
    bool valid = simdutf::validate_utf8(s, len);
    size_t u16len = simdutf::utf16_length_from_utf8(s, len);
    std::printf("simdutf valid=%d utf16_len=%zu\n", valid ? 1 : 0, u16len);
    return (valid && u16len == len) ? 0 : 1;
}
