#include <cassert>
#include <iostream>
#include <string_view>
#include "utf8_range.h"
#include "utf8_validity.h"

int main() {
    std::string_view valid = "Hello, gcpkg \xE4\xB8\x96\xE7\x95\x8C!";
    const unsigned char bad_bytes[] = { 0xFF, 0xFE };
    std::string_view invalid(reinterpret_cast<const char*>(bad_bytes), sizeof(bad_bytes));
    assert(utf8_range::IsStructurallyValid(valid));
    assert(!utf8_range::IsStructurallyValid(invalid));
    assert(utf8_range_IsValid(valid.data(), valid.size()) == 1);
    assert(utf8_range_IsValid(invalid.data(), invalid.size()) == 0);
    std::cout << "utf8-range OK valid_len=" << utf8_range::SpanStructurallyValid(valid) << "\n";
    return 0;
}
