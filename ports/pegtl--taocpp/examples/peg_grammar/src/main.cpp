#include <tao/pegtl.hpp>
#include <cassert>
#include <cstdio>

namespace peg = tao::pegtl;
struct num : peg::plus<peg::digit> {};
struct kv : peg::seq<peg::plus<peg::alpha>, peg::one<'='>, num, peg::eof> {};

int main() {
    peg::memory_input<> valid("port=8080", "valid");
    assert(peg::parse<kv>(valid));
    peg::memory_input<> invalid("port=abc", "invalid");
    assert(!peg::parse<kv>(invalid));
    std::printf("taocpp::pegtl PEG grammar parse verified\n");
    return 0;
}
