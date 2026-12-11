#include <CivetServer.h>
#include <cassert>
#include <iostream>
#include <string>
#include <vector>
class PingHandler : public CivetHandler {
public:
    bool handleGet(CivetServer *, struct mg_connection *conn) override {
        mg_printf(conn, "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\n\r\npong\n");
        return true;
    }
};
int main() {
    mg_init_library(0);
    std::vector<std::string> opts = {"listening_ports", "127.0.0.1:0", "num_threads", "1"};
    CivetServer server(opts);
    PingHandler h;
    server.addHandler("/ping", h);
    auto ports = server.getListeningPorts();
    assert(!ports.empty() && ports[0] > 0);
    std::cout << "civetweb-cpp CivetServer listening on port " << ports[0] << "\n";
    server.close();
    mg_exit_library();
    return 0;
}
