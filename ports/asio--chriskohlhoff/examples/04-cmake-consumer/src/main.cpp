#include <asio.hpp>
#include <iostream>

int main() {
    asio::io_context io;
    int ran = 0;
    asio::post(io, [&] { ran = 1; });
    io.run();
    std::cout << "CMake asio ran=" << ran << "\n";
    return 0;
}
