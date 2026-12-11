#include <asio.hpp>
#include <cassert>
#include <chrono>
#include <iostream>

int main() {
    asio::io_context io;
    bool fired = false;
    asio::steady_timer timer(io, std::chrono::milliseconds(15));
    timer.async_wait([&](const asio::error_code &ec) {
        assert(!ec);
        fired = true;
    });
    io.run();
    assert(fired);
    std::cout << "asio steady_timer fired OK\n";
    return 0;
}
