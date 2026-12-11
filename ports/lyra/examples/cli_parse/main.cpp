#include <lyra/lyra.hpp>
#include <cstdio>
#include <string>

int main() {
    int port = 0;
    std::string host;
    auto cli = lyra::cli()
        | lyra::opt(port, "port")["-p"]["--port"]("Port")
        | lyra::opt(host, "host")["-h"]["--host"]("Host");
    auto res = cli.parse({ "app", "-p", "8080", "--host", "localhost" });
    std::printf("lyra ok=%d host=%s port=%d\n", (int)bool(res), host.c_str(), port);
    return (res && port == 8080 && host == "localhost") ? 0 : 1;
}
