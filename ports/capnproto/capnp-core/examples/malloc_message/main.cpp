#include <capnp/message.h>
#include <iostream>

int main() {
    capnp::MallocMessageBuilder msg;
    auto segs = msg.getSegmentsForOutput();
    std::cout << "capnp-core segments=" << segs.size() << "\n";
    return 0;
}
