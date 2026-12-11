#include <OpenEXR/IexBaseExc.h>
#include <cstdio>
#include <string>

int main() {
    try {
        throw Iex::ArgExc("bad argument");
    } catch (const Iex::BaseExc &e) {
        std::printf("openexr-iex caught: %s\n", e.what());
        return std::string(e.what()) == "bad argument" ? 0 : 1;
    }
    return 2;
}
