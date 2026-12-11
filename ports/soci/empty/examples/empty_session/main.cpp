#include <soci/soci.h>
#include <soci/empty/soci-empty.h>
#include <cstdio>

int main() {
    soci::session sql(soci::empty, "demo");
    int x = 0;
    sql << "select 1", soci::into(x);
    std::printf("soci-empty session ok\n");
    return 0;
}
