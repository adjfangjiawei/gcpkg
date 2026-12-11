#include <nfd.h>
#include <cstdio>

int main() {
    const char *err = NFD_GetError();
    std::printf("nfd-extended header/lib OK (err=%s)\n", err ? err : "(none)");
    return 0;
}
