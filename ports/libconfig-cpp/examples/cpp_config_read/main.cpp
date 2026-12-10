#include <libconfig.h++>
#include <cstdio>
#include <string>

int main() {
    libconfig::Config cfg;
    cfg.readString("service = { host = \"127.0.0.1\"; workers = 4; };");
    std::string host = cfg.lookup("service.host");
    int workers = cfg.lookup("service.workers");
    std::printf("host=%s workers=%d\n", host.c_str(), workers);
    return (host == "127.0.0.1" && workers == 4) ? 0 : 1;
}
