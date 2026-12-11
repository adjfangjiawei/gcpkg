#include <zmq.hpp>
#include <iostream>

int main() {
    auto ver = zmq::version();
    zmq::context_t ctx(1);
    std::cout << "cppzmq zmq=" << std::get<0>(ver) << "." << std::get<1>(ver)
              << "." << std::get<2>(ver) << "\n";
    return (std::get<0>(ver) >= 4) ? 0 : 1;
}
