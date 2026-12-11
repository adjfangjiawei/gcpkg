#include <soci/soci.h>
#include <cstdio>

int main() {
    soci::values v;
    v.set("id", 7);
    int id = v.get<int>("id");
    std::printf("soci-core values id=%d\n", id);
    return id == 7 ? 0 : 1;
}
