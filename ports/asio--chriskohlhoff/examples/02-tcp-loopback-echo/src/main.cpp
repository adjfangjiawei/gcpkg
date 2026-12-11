#include <asio.hpp>
#include <cassert>
#include <iostream>
#include <string>

using asio::ip::tcp;

int main() {
    asio::io_context io;
    tcp::acceptor acc(io, tcp::endpoint(asio::ip::make_address("127.0.0.1"), 0));
    auto ep = acc.local_endpoint();
    tcp::socket server_sock(io), client_sock(io);
    char sbuf[32] = {}, cbuf[32] = {};

    acc.async_accept(server_sock, [&](const asio::error_code &ec) {
        assert(!ec);
        asio::async_read(server_sock, asio::buffer(sbuf, 4), [&](const asio::error_code &ec2, size_t n) {
            assert(!ec2 && n == 4);
            asio::async_write(server_sock, asio::buffer(sbuf, n), [](const asio::error_code &ec3, size_t) { assert(!ec3); });
        });
    });

    client_sock.async_connect(ep, [&](const asio::error_code &ec) {
        assert(!ec);
        asio::async_write(client_sock, asio::buffer("ping", 4), [&](const asio::error_code &ec2, size_t) {
            assert(!ec2);
            asio::async_read(client_sock, asio::buffer(cbuf, 4), [&](const asio::error_code &ec3, size_t n) {
                assert(!ec3 && n == 4 && std::string(cbuf, 4) == "ping");
            });
        });
    });

    io.run();
    std::cout << "asio TCP loopback echo: " << std::string(cbuf, 4) << " on port " << ep.port() << "\n";
    return 0;
}
