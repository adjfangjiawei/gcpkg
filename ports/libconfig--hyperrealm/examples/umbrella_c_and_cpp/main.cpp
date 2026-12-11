#include <libconfig.h>
#include <libconfig.h++>
#include <cstdio>

int main() {
    libconfig::Config cfg;
    cfg.readString("version = 173;");
    int v = cfg.lookup("version");
    std::printf("libconfig umbrella version=%d\n", v);
    return v == 173 ? 0 : 1;
}
