#include <cstdlib>
#include <cstdio>

int main() {
    int rc = std::system("ld.lld --version");
    if (rc != 0) {
        std::fprintf(stderr, "ld.lld --version failed with code %d\n", rc);
        return 1;
    }
    return 0;
}
