#include <tao/pegtl.hpp>
#include <cstdio>

namespace peg = tao::pegtl;
struct num : peg::plus<peg::digit> {};
struct kv : peg::seq<peg::plus<peg::alpha>, peg::one<'='>, num, peg::eof> {};

int main() {
    peg::memory_input<> in("port=8080", "mem");
    bool ok = peg::parse<kv>(in);
    std::printf("pegtl parse=%d\n", (int)ok);
    return ok ? 0 : 1;
}
