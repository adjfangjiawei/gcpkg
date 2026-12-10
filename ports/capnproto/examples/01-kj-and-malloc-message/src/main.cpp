#include <capnp/message.h>
#include <capnp/serialize.h>
#include <kj/string.h>
#include <cassert>
#include <iostream>

int main() {
    auto s = kj::str("capnproto-", 1, ".", 1);
    assert(s == "capnproto-1.1");
    capnp::MallocMessageBuilder msg;
    auto words = capnp::messageToFlatArray(msg);
    std::cout << "Cap'n Proto umbrella kj=" << s.cStr() << " flat_words=" << words.size() << "\n";
    return 0;
}
