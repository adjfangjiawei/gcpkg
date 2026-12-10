#include <asio.hpp>
#include <cassert>
#include <iostream>

int main() {
    asio::thread_pool pool(4);
    auto strand = asio::make_strand(pool);
    int counter = 0;
    for (int i = 0; i < 1000; ++i) {
        asio::post(strand, [&] { ++counter; });
    }
    pool.join();
    assert(counter == 1000);
    std::cout << "asio thread_pool + strand counter=" << counter << "\n";
    return 0;
}
